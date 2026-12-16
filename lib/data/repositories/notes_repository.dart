import 'dart:async';

import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';
import 'package:keep_vault/data/models/security_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

abstract class NotesRepository {
  Future<List<Note>> fetchNotes(String userId);
  Future<Note> upsertNote(Note note);
  Future<void> deleteNotePermanently(String noteId);
  Future<void> emptyTrash(String userId);

  Future<List<NoteLabel>> fetchLabels(String userId);
  Future<NoteLabel> createLabel({required String userId, required String name});
  Future<NoteLabel> renameLabel({
    required String labelId,
    required String name,
  });
  Future<void> deleteLabel(String labelId);

  Future<SecurityPreferences?> fetchSecurityPreferences(String userId);
  Future<void> saveSecurityPreferences(
    String userId,
    SecurityPreferences prefs,
  );

  /// Emits whenever remote changes happen so the UI stays in sync across devices.
  Stream<void> watchRemoteChanges(String userId);
}

class SupabaseNotesRepository implements NotesRepository {
  SupabaseNotesRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Note>> fetchNotes(String userId) async {
    final List<dynamic> rows = await _client
        .from('notes')
        .select('*, note_checklist_items(*), note_labels(label_id)')
        .eq('user_id', userId)
        .order('is_pinned', ascending: false)
        .order('updated_at', ascending: false);

    return rows
        .map((dynamic row) => Note.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Note> upsertNote(Note note) async {
    final Map<String, dynamic> savedRow = await _client
        .from('notes')
        .upsert(note.toUpsertJson())
        .select()
        .single();

    // Non-destructive checklist sync: upsert current items FIRST, then delete
    // only removed IDs so a failed write never wipes existing items in Supabase.
    if (note.checklistItems.isNotEmpty) {
      final List<Map<String, dynamic>> payload = <Map<String, dynamic>>[
        for (int i = 0; i < note.checklistItems.length; i++)
          note.checklistItems[i].toUpsertJson(
            noteId: note.id,
            userId: note.userId,
            index: i,
          ),
      ];
      await _client.from('note_checklist_items').upsert(payload);

      final List<String> keepIds = note.checklistItems
          .map((ChecklistItem item) => item.id)
          .toList();
      final String inClause = '(${keepIds.map((String id) => '"$id"').join(',')})';
      await _client
          .from('note_checklist_items')
          .delete()
          .eq('note_id', note.id)
          .eq('user_id', note.userId)
          .not('id', 'in', inClause);
    } else {
      await _client
          .from('note_checklist_items')
          .delete()
          .eq('note_id', note.id)
          .eq('user_id', note.userId);
    }

    // Sync note-label associations.
    await _client
        .from('note_labels')
        .delete()
        .eq('note_id', note.id)
        .eq('user_id', note.userId);

    if (note.labelIds.isNotEmpty) {
      final List<Map<String, dynamic>> labelLinks = note.labelIds
          .toSet()
          .map(
            (String labelId) => <String, dynamic>{
              'note_id': note.id,
              'label_id': labelId,
              'user_id': note.userId,
            },
          )
          .toList();
      await _client.from('note_labels').insert(labelLinks);
    }

    return Note.fromJson(
      savedRow,
      checklistItems: note.checklistItems,
      labelIds: note.labelIds,
    );
  }

  @override
  Future<void> deleteNotePermanently(String noteId) async {
    await _client.from('notes').delete().eq('id', noteId);
  }

  @override
  Future<void> emptyTrash(String userId) async {
    await _client.rpc<int>('empty_trash');
  }

  @override
  Future<List<NoteLabel>> fetchLabels(String userId) async {
    final List<dynamic> rows = await _client
        .from('labels')
        .select()
        .eq('user_id', userId)
        .order('name', ascending: true);

    return rows
        .map((dynamic row) => NoteLabel.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<NoteLabel> createLabel({
    required String userId,
    required String name,
  }) async {
    final Map<String, dynamic> row = await _client
        .from('labels')
        .insert(<String, dynamic>{'user_id': userId, 'name': name.trim()})
        .select()
        .single();
    return NoteLabel.fromJson(row);
  }

  @override
  Future<NoteLabel> renameLabel({
    required String labelId,
    required String name,
  }) async {
    final Map<String, dynamic> row = await _client
        .from('labels')
        .update(<String, dynamic>{'name': name.trim()})
        .eq('id', labelId)
        .select()
        .single();
    return NoteLabel.fromJson(row);
  }

  @override
  Future<void> deleteLabel(String labelId) async {
    await _client.from('labels').delete().eq('id', labelId);
  }

  @override
  Future<SecurityPreferences?> fetchSecurityPreferences(String userId) async {
    final Map<String, dynamic>? row = await _client
        .from('user_security_preferences')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    if (row == null) return null;
    return SecurityPreferences.fromJson(row);
  }

  @override
  Future<void> saveSecurityPreferences(
    String userId,
    SecurityPreferences prefs,
  ) async {
    await _client
        .from('user_security_preferences')
        .upsert(prefs.toJson(userId: userId));
  }

  @override
  Stream<void> watchRemoteChanges(String userId) {
    final StreamController<void> controller = StreamController<void>.broadcast();
    final RealtimeChannel channel = _client.channel('keepvault-$userId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'notes',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (_) {
          if (!controller.isClosed) controller.add(null);
        },
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'labels',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (_) {
          if (!controller.isClosed) controller.add(null);
        },
      )
      ..subscribe();

    controller.onCancel = () async {
      await _client.removeChannel(channel);
    };

    return controller.stream;
  }
}

/// Local in-memory implementation used for automated tests and unconfigured
/// local preview runs.
class InMemoryNotesRepository implements NotesRepository {
  InMemoryNotesRepository({bool seedDemoData = true}) {
    if (seedDemoData) {
      _seed();
    }
  }

  static const Uuid _uuid = Uuid();
  final List<Note> _notes = <Note>[];
  final List<NoteLabel> _labels = <NoteLabel>[];
  SecurityPreferences _prefs = const SecurityPreferences();

  void _seed() {
    final DateTime now = DateTime.now();
    final NoteLabel work = NoteLabel(
      id: 'label-work',
      name: 'Trabalho',
      createdAt: now.subtract(const Duration(days: 5)),
    );
    final NoteLabel personal = NoteLabel(
      id: 'label-personal',
      name: 'Pessoal',
      createdAt: now.subtract(const Duration(days: 4)),
    );
    final NoteLabel finance = NoteLabel(
      id: 'label-finance',
      name: 'Cofre',
      createdAt: now.subtract(const Duration(days: 3)),
    );
    _labels.addAll(<NoteLabel>[work, personal, finance]);

    _notes.addAll(<Note>[
      Note(
        id: 'note-welcome',
        userId: 'local-demo-user',
        title: 'Bem-vindo ao KeepVault',
        content:
            'Suas notas no estilo Google Keep agora ficam protegidas por autenticação Supabase e impressão digital.\n\nToque no escudo na barra superior para trancar o app instantaneamente.',
        colorKey: 'sand',
        isPinned: true,
        labelIds: <String>[personal.id],
        createdAt: now.subtract(const Duration(hours: 6)),
        updatedAt: now.subtract(const Duration(minutes: 15)),
      ),
      Note(
        id: 'note-vault-secret',
        userId: 'local-demo-user',
        title: 'Códigos de recuperação',
        content:
            'Banco principal: cofre físico gaveta 2\nChave SSH backup: pen-drive metálico\nPIN cartão corporativo: renovado em dezembro',
        colorKey: 'storm',
        isPinned: true,
        isLocked: true,
        labelIds: <String>[finance.id],
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(hours: 2)),
      ),
      Note(
        id: 'note-checklist',
        userId: 'local-demo-user',
        title: 'Compras da semana',
        content: '',
        type: NoteType.checklist,
        colorKey: 'mint',
        checklistItems: const <ChecklistItem>[
          ChecklistItem(
            id: 'ci-1',
            text: 'Café em grãos',
            details: 'Torra média, pacote de 500g',
            position: 0,
          ),
          ChecklistItem(id: 'ci-2', text: 'Azeite extra virgem', position: 1),
          ChecklistItem(id: 'ci-3', text: 'Pão de fermentação natural', position: 2),
          ChecklistItem(
            id: 'ci-4',
            text: 'Frutas da estação',
            isChecked: true,
            position: 3,
          ),
        ],
        labelIds: <String>[personal.id],
        createdAt: now.subtract(const Duration(hours: 12)),
        updatedAt: now.subtract(const Duration(hours: 1)),
      ),
      Note(
        id: 'note-sprint',
        userId: 'local-demo-user',
        title: 'Pauta da reunião de produto',
        content:
            '• Revisar políticas RLS no Supabase\n• Validar biometria em Android e iOS\n• Publicar build de homologação',
        colorKey: 'fog',
        labelIds: <String>[work.id],
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(hours: 5)),
      ),
    ]);
  }

  @override
  Future<List<Note>> fetchNotes(String userId) async {
    final List<Note> sorted = List<Note>.from(_notes)
      ..sort((Note a, Note b) {
        if (a.isPinned != b.isPinned) {
          return a.isPinned ? -1 : 1;
        }
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return sorted;
  }

  @override
  Future<Note> upsertNote(Note note) async {
    final Note updated = note.copyWith(updatedAt: DateTime.now());
    final int idx = _notes.indexWhere((Note n) => n.id == note.id);
    if (idx >= 0) {
      _notes[idx] = updated;
    } else {
      _notes.insert(0, updated);
    }
    return updated;
  }

  @override
  Future<void> deleteNotePermanently(String noteId) async {
    _notes.removeWhere((Note n) => n.id == noteId);
  }

  @override
  Future<void> emptyTrash(String userId) async {
    _notes.removeWhere((Note n) => n.isTrashed);
  }

  @override
  Future<List<NoteLabel>> fetchLabels(String userId) async {
    final List<NoteLabel> sorted = List<NoteLabel>.from(_labels)
      ..sort(
        (NoteLabel a, NoteLabel b) =>
            a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    return sorted;
  }

  @override
  Future<NoteLabel> createLabel({
    required String userId,
    required String name,
  }) async {
    final NoteLabel label = NoteLabel(
      id: _uuid.v4(),
      name: name.trim(),
      createdAt: DateTime.now(),
    );
    _labels.add(label);
    return label;
  }

  @override
  Future<NoteLabel> renameLabel({
    required String labelId,
    required String name,
  }) async {
    final int idx = _labels.indexWhere((NoteLabel l) => l.id == labelId);
    if (idx < 0) {
      throw StateError('Marcador não encontrado');
    }
    final NoteLabel updated = _labels[idx].copyWith(name: name.trim());
    _labels[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteLabel(String labelId) async {
    _labels.removeWhere((NoteLabel l) => l.id == labelId);
    for (int i = 0; i < _notes.length; i++) {
      if (_notes[i].labelIds.contains(labelId)) {
        _notes[i] = _notes[i].copyWith(
          labelIds: _notes[i].labelIds
              .where((String id) => id != labelId)
              .toList(),
        );
      }
    }
  }

  @override
  Future<SecurityPreferences?> fetchSecurityPreferences(String userId) async =>
      _prefs;

  @override
  Future<void> saveSecurityPreferences(
    String userId,
    SecurityPreferences prefs,
  ) async {
    _prefs = prefs;
  }

  @override
  Stream<void> watchRemoteChanges(String userId) => const Stream<void>.empty();
}

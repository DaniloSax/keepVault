import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';
import 'package:keep_vault/data/models/security_preferences.dart';
import 'package:keep_vault/data/repositories/notes_repository.dart';
import 'package:keep_vault/data/services/local_notes_cache.dart';
import 'package:keep_vault/data/services/secure_preferences_store.dart';
import 'package:keep_vault/state/notes_controller.dart';

class _SpyNotesRepository implements NotesRepository {
  _SpyNotesRepository(this._inner);

  final InMemoryNotesRepository _inner;
  final StreamController<void> realtimeController =
      StreamController<void>.broadcast();

  int fetchNotesCalls = 0;
  int upsertNoteCalls = 0;
  bool failNextFetch = false;

  @override
  Future<List<Note>> fetchNotes(String userId) async {
    fetchNotesCalls++;
    if (failNextFetch) {
      throw Exception('offline');
    }
    return _inner.fetchNotes(userId);
  }

  @override
  Future<Note> upsertNote(Note note) {
    upsertNoteCalls++;
    return _inner.upsertNote(note);
  }

  @override
  Future<void> deleteNotePermanently(String noteId) =>
      _inner.deleteNotePermanently(noteId);

  @override
  Future<void> emptyTrash(String userId) => _inner.emptyTrash(userId);

  @override
  Future<List<NoteLabel>> fetchLabels(String userId) async {
    if (failNextFetch) {
      throw Exception('offline');
    }
    return _inner.fetchLabels(userId);
  }

  @override
  Future<NoteLabel> createLabel({required String userId, required String name}) =>
      _inner.createLabel(userId: userId, name: name);

  @override
  Future<NoteLabel> renameLabel({required String labelId, required String name}) =>
      _inner.renameLabel(labelId: labelId, name: name);

  @override
  Future<void> deleteLabel(String labelId) => _inner.deleteLabel(labelId);

  @override
  Future<SecurityPreferences?> fetchSecurityPreferences(String userId) =>
      _inner.fetchSecurityPreferences(userId);

  @override
  Future<void> saveSecurityPreferences(
    String userId,
    SecurityPreferences prefs,
  ) => _inner.saveSecurityPreferences(userId, prefs);

  @override
  Stream<void> watchRemoteChanges(String userId) => realtimeController.stream;
}

void main() {
  group('NotesController', () {
    late _SpyNotesRepository spyRepo;
    late MemoryNotesCache cache;
    late NotesController controller;

    setUp(() async {
      spyRepo = _SpyNotesRepository(
        InMemoryNotesRepository(seedDemoData: false),
      );
      cache = MemoryNotesCache();
      controller = NotesController(
        repository: spyRepo,
        preferencesStore: MemoryPreferencesStore(),
        cache: cache,
      );
      await controller.loadForUser('user-test');
    });

    tearDown(() async {
      controller.dispose();
      await spyRepo.realtimeController.close();
    });

    test('creates, pins, archives, trashes, restores and empties trash', () async {
      final Note draft = controller.createDraftNote().copyWith(
        title: 'Ideia de projeto',
        content: 'Integrar Flutter e Supabase',
        colorKey: 'mint',
      );
      final Note? saved = await controller.saveNote(draft);
      expect(saved, isNotNull);
      expect(controller.visibleNotes.length, 1);

      await controller.togglePin(saved!);
      expect(controller.pinnedVisibleNotes.length, 1);
      expect(controller.unpinnedVisibleNotes.length, 0);

      final Note pinned = controller.pinnedVisibleNotes.first;
      await controller.toggleArchive(pinned);
      expect(controller.visibleNotes, isEmpty);

      controller.selectDestination(KeepDestination.archive);
      expect(controller.visibleNotes.length, 1);

      await controller.moveToTrash(controller.visibleNotes.first);
      expect(controller.visibleNotes, isEmpty);

      controller.selectDestination(KeepDestination.trash);
      expect(controller.visibleNotes.length, 1);

      await controller.restoreFromTrash(controller.visibleNotes.first);
      expect(controller.visibleNotes, isEmpty);

      controller.selectDestination(KeepDestination.notes);
      expect(controller.visibleNotes.length, 1);

      await controller.moveToTrash(controller.visibleNotes.first);
      controller.selectDestination(KeepDestination.trash);
      await controller.emptyTrash();
      expect(controller.visibleNotes, isEmpty);
    });

    test('does not leak locked note body in search results', () async {
      final Note locked = controller.createDraftNote(locked: true).copyWith(
        title: 'Cofre bancário',
        content: 'codigo-ultra-secreto-9988',
      );
      final Note regular = controller.createDraftNote().copyWith(
        title: 'Lista de tarefas',
        content: 'Revisar codigo-ultra-secreto-publico',
      );
      await controller.saveNote(locked);
      await controller.saveNote(regular);

      controller.setSearchQuery('codigo-ultra-secreto-9988');
      expect(controller.searchResults, isEmpty);

      // Still findable by its visible title.
      controller.setSearchQuery('Cofre bancário');
      expect(controller.searchResults.length, 1);
      expect(controller.searchResults.first.id, locked.id);
    });

    test('manages labels and filters notes by label', () async {
      final NoteLabel? label = await controller.createLabel('Pessoal');
      expect(label, isNotNull);

      final Note note = controller.createDraftNote().copyWith(
        title: 'Consulta médica',
        labelIds: <String>[label!.id],
      );
      await controller.saveNote(note);

      controller.selectDestination(KeepDestination.label, labelId: label.id);
      expect(controller.visibleNotes.length, 1);

      await controller.renameLabel(label.id, 'Saúde');
      expect(controller.activeLabel?.name, 'Saúde');

      await controller.deleteLabel(label.id);
      expect(controller.labels, isEmpty);
      expect(controller.destination, KeepDestination.notes);
      expect(controller.allNotes.first.labelIds, isEmpty);
    });

    test('saves and searches checklist item details and caches them', () async {
      final Note checklist = controller
          .createDraftNote(type: NoteType.checklist)
          .copyWith(
            title: 'Checklist de viagem',
            checklistItems: const <ChecklistItem>[
              ChecklistItem(
                id: 'item-1',
                text: 'Passaporte',
                details: 'Verificar validade mínima de 6 meses',
                position: 0,
              ),
            ],
          );

      final Note? saved = await controller.saveNote(checklist);
      expect(saved, isNotNull);
      expect(
        saved!.checklistItems.first.details,
        'Verificar validade mínima de 6 meses',
      );

      // Verify JSON round-trip through LocalNotesCache preserves checklist details.
      final CachedVaultSnapshot? cached = await cache.read('user-test');
      expect(cached, isNotNull);
      final CachedVaultSnapshot decoded =
          CachedVaultSnapshot.fromJson(cached!.toJson());
      expect(
        decoded.notes.first.checklistItems.first.details,
        'Verificar validade mínima de 6 meses',
      );

      controller.setSearchQuery('validade mínima');
      expect(controller.searchResults.length, 1);
      expect(controller.searchResults.first.id, saved.id);
    });

    test('hydrates immediately from local cache onload when offline, skips unchanged saves, and clears cache on sign-out', () async {
      // Save one note so cache is populated.
      final Note note = controller.createDraftNote().copyWith(
        title: 'Nota em cache',
        content: 'Disponível offline',
      );
      final Note? saved = await controller.saveNote(note);
      expect(spyRepo.upsertNoteCalls, 1);

      // Saving the exact same unchanged note must NOT trigger another Supabase write.
      await controller.saveNote(saved!);
      expect(spyRepo.upsertNoteCalls, 1);

      // Simulate cold start while offline: controller should hydrate from local cache cleanly.
      spyRepo.failNextFetch = true;
      final NotesController offlineController = NotesController(
        repository: spyRepo,
        preferencesStore: MemoryPreferencesStore(),
        cache: cache,
      );
      await offlineController.loadForUser('user-test');

      expect(offlineController.allNotes.length, 1);
      expect(offlineController.allNotes.first.title, 'Nota em cache');
      expect(offlineController.errorMessage, isNull);

      // Sign-out clears user's local cache for security.
      offlineController.clearUserData();
      await Future<void>.delayed(Duration.zero);
      expect(await cache.read('user-test'), isNull);
      offlineController.dispose();
    });
  });
}

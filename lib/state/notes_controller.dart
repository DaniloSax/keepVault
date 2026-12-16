import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';
import 'package:keep_vault/data/repositories/notes_repository.dart';
import 'package:keep_vault/data/services/secure_preferences_store.dart';
import 'package:uuid/uuid.dart';

enum KeepDestination {
  notes,
  vault,
  label,
  archive,
  trash,
}

class NotesController extends ChangeNotifier {
  NotesController({
    required this._repository,
    required this._preferencesStore,
  });

  static const Uuid _uuid = Uuid();

  final NotesRepository _repository;
  final SecurePreferencesStore _preferencesStore;

  StreamSubscription<void>? _realtimeSub;
  String? _userId;

  List<Note> _notes = <Note>[];
  List<NoteLabel> _labels = <NoteLabel>[];
  KeepDestination _destination = KeepDestination.notes;
  String? _selectedLabelId;
  bool _isGridLayout = true;
  bool _isLoading = false;
  String? _errorMessage;

  // Search & filter state
  String _searchQuery = '';
  String? _colorFilter;
  bool _onlyChecklistsFilter = false;
  bool _onlyLockedFilter = false;

  // Multi-select state
  final Set<String> _selectedNoteIds = <String>{};

  List<Note> get allNotes => List<Note>.unmodifiable(_notes);
  List<NoteLabel> get labels => List<NoteLabel>.unmodifiable(_labels);
  KeepDestination get destination => _destination;
  String? get selectedLabelId => _selectedLabelId;
  bool get isGridLayout => _isGridLayout;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  String? get colorFilter => _colorFilter;
  bool get onlyChecklistsFilter => _onlyChecklistsFilter;
  bool get onlyLockedFilter => _onlyLockedFilter;
  Set<String> get selectedNoteIds => Set<String>.unmodifiable(_selectedNoteIds);
  bool get isSelectionMode => _selectedNoteIds.isNotEmpty;

  int get lockedNotesCount => _notes
      .where((Note n) => n.isLocked && !n.isTrashed)
      .length;

  NoteLabel? get activeLabel {
    if (_destination != KeepDestination.label || _selectedLabelId == null) {
      return null;
    }
    for (final NoteLabel label in _labels) {
      if (label.id == _selectedLabelId) return label;
    }
    return null;
  }

  Map<String, NoteLabel> get labelsById => <String, NoteLabel>{
    for (final NoteLabel l in _labels) l.id: l,
  };

  List<Note> get visibleNotes {
    return _notes.where((Note note) {
      return switch (_destination) {
        KeepDestination.notes => !note.isArchived && !note.isTrashed,
        KeepDestination.vault => note.isLocked && !note.isTrashed,
        KeepDestination.archive => note.isArchived && !note.isTrashed,
        KeepDestination.trash => note.isTrashed,
        KeepDestination.label =>
          !note.isTrashed &&
              _selectedLabelId != null &&
              note.labelIds.contains(_selectedLabelId),
      };
    }).toList();
  }

  List<Note> get pinnedVisibleNotes {
    if (_destination == KeepDestination.trash ||
        _destination == KeepDestination.archive) {
      return const <Note>[];
    }
    return visibleNotes.where((Note n) => n.isPinned).toList();
  }

  List<Note> get unpinnedVisibleNotes {
    if (_destination == KeepDestination.trash ||
        _destination == KeepDestination.archive) {
      return visibleNotes;
    }
    return visibleNotes.where((Note n) => !n.isPinned).toList();
  }

  List<Note> get searchResults {
    final String query = _searchQuery.trim().toLowerCase();
    return _notes.where((Note note) {
      if (note.isTrashed) return false;
      if (_colorFilter != null && note.colorKey != _colorFilter) return false;
      if (_onlyChecklistsFilter && note.type != NoteType.checklist) {
        return false;
      }
      if (_onlyLockedFilter && !note.isLocked) return false;
      if (query.isEmpty) return true;

      if (note.title.toLowerCase().contains(query)) return true;

      // Never leak redacted content of locked notes via full-text search
      // unless matched by title or label name!
      if (!note.isLocked) {
        if (note.content.toLowerCase().contains(query)) return true;
        for (final ChecklistItem item in note.checklistItems) {
          if (item.text.toLowerCase().contains(query) ||
              item.details.toLowerCase().contains(query)) {
            return true;
          }
        }
      }

      final Map<String, NoteLabel> map = labelsById;
      for (final String labelId in note.labelIds) {
        final String? name = map[labelId]?.name.toLowerCase();
        if (name != null && name.contains(query)) return true;
      }
      return false;
    }).toList();
  }

  Future<void> loadForUser(String userId) async {
    _userId = userId;
    _isLoading = true;
    _errorMessage = null;
    _selectedNoteIds.clear();
    notifyListeners();

    try {
      _isGridLayout = await _preferencesStore.readIsGridLayout();
      final List<dynamic> loaded = await Future.wait<dynamic>(<Future<dynamic>>[
        _repository.fetchNotes(userId),
        _repository.fetchLabels(userId),
      ]);
      _notes = loaded[0] as List<Note>;
      _labels = loaded[1] as List<NoteLabel>;

      await _realtimeSub?.cancel();
      _realtimeSub = _repository.watchRemoteChanges(userId).listen((_) {
        refreshSilently();
      });
    } catch (_) {
      _errorMessage =
          'Não foi possível carregar suas notas. Puxe para atualizar.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshSilently() async {
    final String? userId = _userId;
    if (userId == null) return;
    try {
      final List<dynamic> loaded = await Future.wait<dynamic>(<Future<dynamic>>[
        _repository.fetchNotes(userId),
        _repository.fetchLabels(userId),
      ]);
      _notes = loaded[0] as List<Note>;
      _labels = loaded[1] as List<NoteLabel>;
      _errorMessage = null;
      notifyListeners();
    } catch (_) {
      // Keep current cached state on background refresh failure.
    }
  }

  void clearUserData() {
    _realtimeSub?.cancel();
    _realtimeSub = null;
    _userId = null;
    _notes = <Note>[];
    _labels = <NoteLabel>[];
    _selectedNoteIds.clear();
    _destination = KeepDestination.notes;
    _selectedLabelId = null;
    _searchQuery = '';
    _colorFilter = null;
    _onlyChecklistsFilter = false;
    _onlyLockedFilter = false;
    notifyListeners();
  }

  void selectDestination(KeepDestination destination, {String? labelId}) {
    _destination = destination;
    _selectedLabelId = destination == KeepDestination.label ? labelId : null;
    _selectedNoteIds.clear();
    notifyListeners();
  }

  Future<void> toggleLayout() async {
    _isGridLayout = !_isGridLayout;
    notifyListeners();
    await _preferencesStore.writeIsGridLayout(_isGridLayout);
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setColorFilter(String? colorKey) {
    _colorFilter = _colorFilter == colorKey ? null : colorKey;
    notifyListeners();
  }

  void toggleChecklistsFilter() {
    _onlyChecklistsFilter = !_onlyChecklistsFilter;
    notifyListeners();
  }

  void toggleLockedFilter() {
    _onlyLockedFilter = !_onlyLockedFilter;
    notifyListeners();
  }

  void clearSearchFilters() {
    _searchQuery = '';
    _colorFilter = null;
    _onlyChecklistsFilter = false;
    _onlyLockedFilter = false;
    notifyListeners();
  }

  void toggleNoteSelection(String noteId) {
    if (_selectedNoteIds.contains(noteId)) {
      _selectedNoteIds.remove(noteId);
    } else {
      _selectedNoteIds.add(noteId);
    }
    notifyListeners();
  }

  void clearSelection() {
    if (_selectedNoteIds.isNotEmpty) {
      _selectedNoteIds.clear();
      notifyListeners();
    }
  }

  Note createDraftNote({
    NoteType type = NoteType.text,
    bool locked = false,
  }) {
    final DateTime now = DateTime.now();
    final List<String> initialLabels =
        _destination == KeepDestination.label && _selectedLabelId != null
            ? <String>[_selectedLabelId!]
            : const <String>[];

    return Note(
      id: _uuid.v4(),
      userId: _userId ?? 'local-demo-user',
      title: '',
      content: '',
      type: type,
      isLocked: locked || _destination == KeepDestination.vault,
      checklistItems: type == NoteType.checklist
          ? <ChecklistItem>[
              ChecklistItem(id: _uuid.v4(), text: '', position: 0),
            ]
          : const <ChecklistItem>[],
      labelIds: initialLabels,
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<Note?> saveNote(Note note) async {
    final bool exists = _notes.any((Note n) => n.id == note.id);
    if (!exists && note.isEmptyContent) {
      return null;
    }

    final Note cleaned = note.copyWith(
      checklistItems: note.checklistItems
          .where(
            (ChecklistItem i) =>
                i.text.trim().isNotEmpty || i.details.trim().isNotEmpty,
          )
          .toList(),
      updatedAt: DateTime.now(),
    );

    _upsertLocally(cleaned);
    try {
      final Note persisted = await _repository.upsertNote(cleaned);
      _upsertLocally(persisted);
      return persisted;
    } catch (_) {
      _errorMessage = 'Falha ao sincronizar alteração com o Supabase.';
      notifyListeners();
      return cleaned;
    }
  }

  Future<void> togglePin(Note note) async {
    await saveNote(
      note.copyWith(isPinned: !note.isPinned, isArchived: false),
    );
  }

  Future<void> toggleArchive(Note note) async {
    final bool nextArchive = !note.isArchived;
    await saveNote(
      note.copyWith(
        isArchived: nextArchive,
        isPinned: nextArchive ? false : note.isPinned,
      ),
    );
  }

  Future<void> toggleVaultLock(Note note) async {
    await saveNote(note.copyWith(isLocked: !note.isLocked));
  }

  Future<void> updateColor(Note note, String colorKey) async {
    await saveNote(note.copyWith(colorKey: colorKey));
  }

  Future<void> moveToTrash(Note note) async {
    await saveNote(
      note.copyWith(
        isTrashed: true,
        isPinned: false,
        isArchived: false,
        trashedAt: DateTime.now(),
      ),
    );
  }

  Future<void> restoreFromTrash(Note note) async {
    await saveNote(
      note.copyWith(isTrashed: false, clearTrashedAt: true),
    );
  }

  Future<void> deletePermanently(String noteId) async {
    _notes = _notes.where((Note n) => n.id != noteId).toList();
    _selectedNoteIds.remove(noteId);
    notifyListeners();
    try {
      await _repository.deleteNotePermanently(noteId);
    } catch (_) {
      _errorMessage = 'Erro ao excluir nota permanentemente.';
      notifyListeners();
    }
  }

  Future<void> emptyTrash() async {
    final String? userId = _userId;
    if (userId == null) return;
    _notes = _notes.where((Note n) => !n.isTrashed).toList();
    notifyListeners();
    try {
      await _repository.emptyTrash(userId);
    } catch (_) {
      _errorMessage = 'Erro ao esvaziar a lixeira.';
      notifyListeners();
    }
  }

  Future<Note> duplicateNote(Note source) async {
    final DateTime now = DateTime.now();
    final Note copy = source.copyWith(
      id: _uuid.v4(),
      title: source.title.isEmpty ? '' : '${source.title} (cópia)',
      isPinned: false,
      isTrashed: false,
      checklistItems: source.checklistItems
          .map((ChecklistItem item) => item.copyWith(id: _uuid.v4()))
          .toList(),
      createdAt: now,
      updatedAt: now,
      clearTrashedAt: true,
    );
    await saveNote(copy);
    return copy;
  }

  Future<void> batchPinSelected() async {
    final List<Note> selected = _selectedNotes;
    if (selected.isEmpty) return;
    final bool shouldPin = selected.any((Note n) => !n.isPinned);
    for (final Note note in selected) {
      await saveNote(note.copyWith(isPinned: shouldPin, isArchived: false));
    }
    clearSelection();
  }

  Future<void> batchColorSelected(String colorKey) async {
    final List<Note> selected = _selectedNotes;
    for (final Note note in selected) {
      await saveNote(note.copyWith(colorKey: colorKey));
    }
    clearSelection();
  }

  Future<void> batchArchiveSelected() async {
    final List<Note> selected = _selectedNotes;
    if (selected.isEmpty) return;
    final bool shouldArchive = _destination != KeepDestination.archive;
    for (final Note note in selected) {
      await saveNote(
        note.copyWith(
          isArchived: shouldArchive,
          isPinned: shouldArchive ? false : note.isPinned,
        ),
      );
    }
    clearSelection();
  }

  Future<void> batchTrashSelected() async {
    final List<Note> selected = _selectedNotes;
    for (final Note note in selected) {
      await moveToTrash(note);
    }
    clearSelection();
  }

  Future<void> batchLockSelected({required bool lock}) async {
    final List<Note> selected = _selectedNotes;
    for (final Note note in selected) {
      await saveNote(note.copyWith(isLocked: lock));
    }
    clearSelection();
  }

  Future<NoteLabel?> createLabel(String rawName) async {
    final String name = rawName.trim();
    final String? userId = _userId;
    if (name.isEmpty || userId == null) return null;

    final bool duplicate = _labels.any(
      (NoteLabel l) => l.name.toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) return null;

    final NoteLabel created = await _repository.createLabel(
      userId: userId,
      name: name,
    );
    _labels = <NoteLabel>[..._labels, created]
      ..sort(
        (NoteLabel a, NoteLabel b) =>
            a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    notifyListeners();
    return created;
  }

  Future<void> renameLabel(String labelId, String rawName) async {
    final String name = rawName.trim();
    if (name.isEmpty) return;
    final NoteLabel updated = await _repository.renameLabel(
      labelId: labelId,
      name: name,
    );
    _labels = _labels
        .map((NoteLabel l) => l.id == labelId ? updated : l)
        .toList()
      ..sort(
        (NoteLabel a, NoteLabel b) =>
            a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    notifyListeners();
  }

  Future<void> deleteLabel(String labelId) async {
    _labels = _labels.where((NoteLabel l) => l.id != labelId).toList();
    _notes = _notes
        .map(
          (Note n) => n.labelIds.contains(labelId)
              ? n.copyWith(
                  labelIds: n.labelIds
                      .where((String id) => id != labelId)
                      .toList(),
                )
              : n,
        )
        .toList();
    if (_selectedLabelId == labelId) {
      _destination = KeepDestination.notes;
      _selectedLabelId = null;
    }
    notifyListeners();
    await _repository.deleteLabel(labelId);
  }

  List<Note> get _selectedNotes =>
      _notes.where((Note n) => _selectedNoteIds.contains(n.id)).toList();

  void _upsertLocally(Note note) {
    final List<Note> next = List<Note>.from(_notes);
    final int idx = next.indexWhere((Note n) => n.id == note.id);
    if (idx >= 0) {
      next[idx] = note;
    } else {
      next.insert(0, note);
    }
    next.sort((Note a, Note b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      return b.updatedAt.compareTo(a.updatedAt);
    });
    _notes = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    super.dispose();
  }
}

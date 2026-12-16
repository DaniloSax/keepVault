import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';
import 'package:keep_vault/data/repositories/notes_repository.dart';
import 'package:keep_vault/data/services/local_notes_cache.dart';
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
    LocalNotesCache? cache,
    DateTime Function()? clock,
  }) : _cache = cache ?? SharedPrefsNotesCache(),
       _clock = clock ?? DateTime.now;

  static const Uuid _uuid = Uuid();
  static const Duration _selfEchoSuppressionWindow = Duration(milliseconds: 2500);
  static const Duration _realtimeDebounceDuration = Duration(milliseconds: 800);

  final NotesRepository _repository;
  final SecurePreferencesStore _preferencesStore;
  final LocalNotesCache _cache;
  final DateTime Function() _clock;

  StreamSubscription<void>? _realtimeSub;
  Timer? _realtimeDebounceTimer;
  String? _userId;
  DateTime? _lastSyncedAt;
  DateTime? _lastLocalMutationAt;

  List<Note> _notes = <Note>[];
  List<NoteLabel> _labels = <NoteLabel>[];
  KeepDestination _destination = KeepDestination.notes;
  String? _selectedLabelId;
  bool _isGridLayout = true;
  bool _isLoading = false;
  bool _isSyncing = false;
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
  bool get isSyncing => _isSyncing;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  String? get colorFilter => _colorFilter;
  bool get onlyChecklistsFilter => _onlyChecklistsFilter;
  bool get onlyLockedFilter => _onlyLockedFilter;
  Set<String> get selectedNoteIds => Set<String>.unmodifiable(_selectedNoteIds);
  bool get isSelectionMode => _selectedNoteIds.isNotEmpty;

  int get lockedNotesCount =>
      _notes.where((Note n) => n.isLocked && !n.isTrashed).length;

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

  /// Stale-While-Revalidate onload strategy:
  /// 1. Hydrate immediately from local cache for instant startup & offline access.
  /// 2. Revalidate once with Supabase in the background and update the cache.
  Future<void> loadForUser(String userId) async {
    _userId = userId;
    _errorMessage = null;
    _selectedNoteIds.clear();
    _isGridLayout = await _preferencesStore.readIsGridLayout();

    // Step 1: Hydrate from local cache if available.
    final CachedVaultSnapshot? cached = await _cache.read(userId);
    final bool hadCache = cached != null;
    if (cached != null) {
      _notes = _sortedNotes(cached.notes);
      _labels = _sortedLabels(cached.labels);
      _lastSyncedAt = cached.syncedAt;
      _isLoading = false;
      notifyListeners();
    } else {
      _isLoading = true;
      notifyListeners();
    }

    // Step 2: Revalidate once with Supabase onload.
    _isSyncing = true;
    try {
      final List<dynamic> loaded = await Future.wait<dynamic>(<Future<dynamic>>[
        _repository.fetchNotes(userId),
        _repository.fetchLabels(userId),
      ]);
      // Guard against sign-out / user switch while awaiting network.
      if (_userId != userId) return;

      _notes = _sortedNotes(loaded[0] as List<Note>);
      _labels = _sortedLabels(loaded[1] as List<NoteLabel>);
      _lastSyncedAt = _clock();
      _errorMessage = null;
      await _persistCache();

      await _realtimeSub?.cancel();
      _realtimeSub = _repository.watchRemoteChanges(userId).listen((_) {
        _scheduleRealtimeRevalidate();
      });
    } catch (_) {
      if (!hadCache) {
        _errorMessage =
            'Não foi possível carregar suas notas. Puxe para atualizar.';
      }
    } finally {
      _isLoading = false;
      _isSyncing = false;
      notifyListeners();
    }
  }

  void _scheduleRealtimeRevalidate() {
    // Ignore Realtime echoes triggered by our own recent write-through transactions.
    final DateTime? lastWrite = _lastLocalMutationAt;
    if (lastWrite != null &&
        _clock().difference(lastWrite) < _selfEchoSuppressionWindow) {
      return;
    }

    _realtimeDebounceTimer?.cancel();
    _realtimeDebounceTimer = Timer(_realtimeDebounceDuration, () {
      refreshSilently();
    });
  }

  /// Manual pull-to-refresh or debounced external Realtime sync.
  Future<void> refreshSilently() async {
    final String? userId = _userId;
    if (userId == null || _isSyncing) return;
    _isSyncing = true;
    try {
      final List<dynamic> loaded = await Future.wait<dynamic>(<Future<dynamic>>[
        _repository.fetchNotes(userId),
        _repository.fetchLabels(userId),
      ]);
      if (_userId != userId) return;

      _notes = _sortedNotes(loaded[0] as List<Note>);
      _labels = _sortedLabels(loaded[1] as List<NoteLabel>);
      _lastSyncedAt = _clock();
      _errorMessage = null;
      await _persistCache();
      notifyListeners();
    } catch (_) {
      // Keep cached state intact when offline.
    } finally {
      _isSyncing = false;
    }
  }

  void clearUserData() {
    final String? previousUserId = _userId;
    _realtimeDebounceTimer?.cancel();
    _realtimeDebounceTimer = null;
    _realtimeSub?.cancel();
    _realtimeSub = null;
    _userId = null;
    _lastSyncedAt = null;
    _lastLocalMutationAt = null;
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

    if (previousUserId != null) {
      unawaited(_cache.clear(previousUserId));
    }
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

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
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
    final DateTime now = _clock();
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
    final int existingIdx = _notes.indexWhere((Note n) => n.id == note.id);
    final bool exists = existingIdx >= 0;
    if (!exists && note.isEmptyContent) {
      return null;
    }

    final List<ChecklistItem> cleanedItems = <ChecklistItem>[
      for (final ChecklistItem item in note.checklistItems)
        if (item.text.trim().isNotEmpty || item.details.trim().isNotEmpty) item,
    ];
    final List<ChecklistItem> normalizedItems = <ChecklistItem>[
      for (int i = 0; i < cleanedItems.length; i++)
        cleanedItems[i].copyWith(position: i),
    ];

    final Note candidate = note.copyWith(checklistItems: normalizedItems);

    // Skip network & cache churn if an existing note was opened and closed unchanged.
    if (exists && _notes[existingIdx].hasSameEditableState(candidate)) {
      return _notes[existingIdx];
    }

    final Note cleaned = candidate.copyWith(updatedAt: _clock());

    _lastLocalMutationAt = _clock();
    _upsertLocally(cleaned);
    await _persistCache();

    try {
      final Note persisted = await _repository.upsertNote(cleaned);
      _lastLocalMutationAt = _clock();
      _upsertLocally(persisted);
      _lastSyncedAt = _clock();
      _errorMessage = null;
      await _persistCache();
      return persisted;
    } catch (error) {
      final String msg = error.toString().toLowerCase();
      if (msg.contains('details') && msg.contains('note_checklist_items')) {
        _errorMessage =
            'Coluna "details" ausente no Supabase. Execute a migration 20261216000002 no SQL Editor.';
      } else {
        _errorMessage = 'Falha ao sincronizar alteração com o Supabase.';
      }
      debugPrint('KeepVault sync error: $error');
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
        trashedAt: _clock(),
      ),
    );
  }

  Future<void> restoreFromTrash(Note note) async {
    await saveNote(
      note.copyWith(isTrashed: false, clearTrashedAt: true),
    );
  }

  Future<void> deletePermanently(String noteId) async {
    _lastLocalMutationAt = _clock();
    _notes = _notes.where((Note n) => n.id != noteId).toList();
    _selectedNoteIds.remove(noteId);
    notifyListeners();
    await _persistCache();
    try {
      await _repository.deleteNotePermanently(noteId);
      _lastLocalMutationAt = _clock();
      _lastSyncedAt = _clock();
    } catch (_) {
      _errorMessage = 'Erro ao excluir nota permanentemente.';
      notifyListeners();
    }
  }

  Future<void> emptyTrash() async {
    final String? userId = _userId;
    if (userId == null) return;
    _lastLocalMutationAt = _clock();
    _notes = _notes.where((Note n) => !n.isTrashed).toList();
    notifyListeners();
    await _persistCache();
    try {
      await _repository.emptyTrash(userId);
      _lastLocalMutationAt = _clock();
      _lastSyncedAt = _clock();
    } catch (_) {
      _errorMessage = 'Erro ao esvaziar a lixeira.';
      notifyListeners();
    }
  }

  Future<Note> duplicateNote(Note source) async {
    final DateTime now = _clock();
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

  Future<void> batchApplyLabelsSelected({
    required Set<String> addLabelIds,
    required Set<String> removeLabelIds,
  }) async {
    final List<Note> selected = _selectedNotes;
    if (selected.isEmpty) return;
    for (final Note note in selected) {
      final Set<String> next = Set<String>.from(note.labelIds)
        ..addAll(addLabelIds)
        ..removeAll(removeLabelIds);
      await saveNote(note.copyWith(labelIds: next.toList()));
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

    _lastLocalMutationAt = _clock();
    final NoteLabel created = await _repository.createLabel(
      userId: userId,
      name: name,
    );
    _lastLocalMutationAt = _clock();
    _labels = _sortedLabels(<NoteLabel>[..._labels, created]);
    _lastSyncedAt = _clock();
    notifyListeners();
    await _persistCache();
    return created;
  }

  Future<void> renameLabel(String labelId, String rawName) async {
    final String name = rawName.trim();
    if (name.isEmpty) return;
    _lastLocalMutationAt = _clock();
    final NoteLabel updated = await _repository.renameLabel(
      labelId: labelId,
      name: name,
    );
    _lastLocalMutationAt = _clock();
    _labels = _sortedLabels(
      _labels
          .map((NoteLabel l) => l.id == labelId ? updated : l)
          .toList(),
    );
    _lastSyncedAt = _clock();
    notifyListeners();
    await _persistCache();
  }

  Future<void> deleteLabel(String labelId) async {
    _lastLocalMutationAt = _clock();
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
    await _persistCache();
    await _repository.deleteLabel(labelId);
    _lastLocalMutationAt = _clock();
    _lastSyncedAt = _clock();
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
    _notes = _sortedNotes(next);
    notifyListeners();
  }

  Future<void> _persistCache() async {
    final String? userId = _userId;
    if (userId == null) return;
    await _cache.write(
      userId,
      CachedVaultSnapshot(
        notes: _notes,
        labels: _labels,
        syncedAt: _lastSyncedAt ?? _clock(),
      ),
    );
  }

  List<Note> _sortedNotes(List<Note> source) {
    final List<Note> sorted = List<Note>.from(source);
    sorted.sort((Note a, Note b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return sorted;
  }

  List<NoteLabel> _sortedLabels(List<NoteLabel> source) {
    final List<NoteLabel> sorted = List<NoteLabel>.from(source);
    sorted.sort(
      (NoteLabel a, NoteLabel b) =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return sorted;
  }

  @override
  void dispose() {
    _realtimeDebounceTimer?.cancel();
    _realtimeSub?.cancel();
    super.dispose();
  }
}

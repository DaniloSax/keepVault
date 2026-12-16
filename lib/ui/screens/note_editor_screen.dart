import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:keep_vault/core/theme/keep_colors.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';
import 'package:keep_vault/data/services/biometric_service.dart';
import 'package:keep_vault/state/app_scope.dart';
import 'package:keep_vault/state/notes_controller.dart';
import 'package:keep_vault/ui/widgets/note_color_picker_sheet.dart';
import 'package:uuid/uuid.dart';

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({
    super.key,
    required this.initialNote,
    this.isNewNote = false,
  });

  final Note initialNote;
  final bool isNewNote;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen>
    with WidgetsBindingObserver {
  static const Uuid _uuid = Uuid();
  static const Duration _autoSaveDelay = Duration(milliseconds: 1200);

  late Note _note;
  late Note _lastSavedNote;
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  final Map<String, TextEditingController> _itemControllers =
      <String, TextEditingController>{};
  final Map<String, FocusNode> _itemFocusNodes = <String, FocusNode>{};

  Timer? _autoSaveTimer;
  bool _showCompleted = true;
  bool _isSaving = false;
  bool _skipSaveOnExit = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _note = widget.initialNote;
    _lastSavedNote = widget.initialNote;
    _titleController = TextEditingController(text: _note.title)
      ..addListener(_scheduleAutoSave);
    _contentController = TextEditingController(text: _note.content)
      ..addListener(_scheduleAutoSave);
    for (final ChecklistItem item in _note.checklistItems) {
      _registerItemControllers(item);
    }
  }

  void _registerItemControllers(ChecklistItem item) {
    _itemControllers[item.id] = TextEditingController(text: item.text)
      ..addListener(_scheduleAutoSave);
    _itemFocusNodes[item.id] = FocusNode();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // Flush pending checklist/note edits immediately when user minimizes app.
      unawaited(_persistNow());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoSaveTimer?.cancel();
    _titleController.dispose();
    _contentController.dispose();
    for (final TextEditingController controller in _itemControllers.values) {
      controller.dispose();
    }
    for (final FocusNode node in _itemFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _scheduleAutoSave() {
    if (_note.isTrashed || _skipSaveOnExit) return;
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(_autoSaveDelay, () {
      if (!mounted) return;
      unawaited(_persistNow());
    });
  }

  Note _collectCurrentNote() {
    final List<ChecklistItem> updatedItems = <ChecklistItem>[
      for (int i = 0; i < _note.checklistItems.length; i++)
        _note.checklistItems[i].copyWith(
          text: _itemControllers[_note.checklistItems[i].id]?.text ??
              _note.checklistItems[i].text,
          position: i,
        ),
    ];

    return _note.copyWith(
      title: _titleController.text,
      content: _contentController.text,
      checklistItems: updatedItems,
    );
  }

  Future<void> _persistNow() async {
    if (_skipSaveOnExit || _isSaving || !mounted) return;
    _autoSaveTimer?.cancel();
    final Note current = _collectCurrentNote();
    if (current.isEmptyContent && _lastSavedNote.isEmptyContent) {
      return;
    }
    if (!widget.isNewNote && _lastSavedNote.hasSameEditableState(current)) {
      return;
    }
    if (widget.isNewNote &&
        _lastSavedNote.id == current.id &&
        !_lastSavedNote.isEmptyContent &&
        _lastSavedNote.hasSameEditableState(current)) {
      return;
    }

    _isSaving = true;
    try {
      final NotesController notesController = AppScope.of(context).notes;
      final Note? saved = await notesController.saveNote(current);
      if (saved != null) {
        _lastSavedNote = saved;
      }
    } finally {
      _isSaving = false;
    }
  }

  Future<void> _persistIfNeeded() => _persistNow();

  void _toggleNoteType() {
    if (_note.isTrashed) return;
    final Note current = _collectCurrentNote();

    if (current.type == NoteType.text) {
      final List<String> lines = current.content
          .split('\n')
          .map((String l) => l.trim())
          .where((String l) => l.isNotEmpty)
          .toList();
      final List<ChecklistItem> items = lines.isEmpty
          ? <ChecklistItem>[ChecklistItem(id: _uuid.v4(), text: '', position: 0)]
          : <ChecklistItem>[
              for (int i = 0; i < lines.length; i++)
                ChecklistItem(id: _uuid.v4(), text: lines[i], position: i),
            ];

      for (final ChecklistItem item in items) {
        _registerItemControllers(item);
      }

      setState(() {
        _note = current.copyWith(
          type: NoteType.checklist,
          content: '',
          checklistItems: items,
        );
        _contentController.clear();
      });
    } else {
      final String combined = current.checklistItems
          .where(
            (ChecklistItem i) =>
                i.text.trim().isNotEmpty || i.details.trim().isNotEmpty,
          )
          .map((ChecklistItem i) {
            final String title = i.text.trim();
            final String details = i.details.trim();
            if (title.isNotEmpty && details.isNotEmpty) {
              return '$title — $details';
            }
            return title.isNotEmpty ? title : details;
          })
          .join('\n');
      setState(() {
        _note = current.copyWith(
          type: NoteType.text,
          content: combined,
          checklistItems: const <ChecklistItem>[],
        );
        _contentController.text = combined;
      });
    }
  }

  void _addChecklistItem({bool requestFocus = true}) {
    final ChecklistItem item = ChecklistItem(
      id: _uuid.v4(),
      text: '',
      position: _note.checklistItems.length,
    );
    _registerItemControllers(item);

    setState(() {
      _note = _note.copyWith(
        checklistItems: <ChecklistItem>[..._note.checklistItems, item],
      );
    });

    if (requestFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _itemFocusNodes[item.id]?.requestFocus();
      });
    }
  }

  Future<void> _openItemDetailsModal(String itemId) async {
    final int idx =
        _note.checklistItems.indexWhere((ChecklistItem i) => i.id == itemId);
    if (idx < 0) return;

    final ChecklistItem item = _note.checklistItems[idx];
    final String itemTitle =
        (_itemControllers[itemId]?.text ?? item.text).trim();
    final bool readOnly = _note.isTrashed;

    final String? updatedDetails = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ChecklistDetailsModal(
        itemTitle: itemTitle,
        initialDetails: item.details,
        readOnly: readOnly,
      ),
    );

    if (updatedDetails != null && mounted && !readOnly) {
      setState(() {
        _note = _note.copyWith(
          checklistItems: _note.checklistItems
              .map(
                (ChecklistItem current) => current.id == itemId
                    ? current.copyWith(details: updatedDetails.trimRight())
                    : current,
              )
              .toList(),
        );
      });
      unawaited(_persistNow());
    }
  }

  void _toggleChecklistItem(String itemId) {
    setState(() {
      _note = _note.copyWith(
        checklistItems: _note.checklistItems
            .map(
              (ChecklistItem item) => item.id == itemId
                  ? item.copyWith(isChecked: !item.isChecked)
                  : item,
            )
            .toList(),
      );
    });
    _scheduleAutoSave();
  }

  void _removeChecklistItem(String itemId) {
    setState(() {
      _note = _note.copyWith(
        checklistItems: _note.checklistItems
            .where((ChecklistItem item) => item.id != itemId)
            .toList(),
      );
    });
    _itemControllers.remove(itemId)?.dispose();
    _itemFocusNodes.remove(itemId)?.dispose();
    _scheduleAutoSave();
  }

  Future<void> _toggleVaultLock() async {
    if (_note.isTrashed) return;
    final AppScope scope = AppScope.of(context);
    final bool nextLocked = !_note.isLocked;

    if (nextLocked && scope.vault.capability.canAuthenticate) {
      final BiometricAuthResult result = await scope.vault.verifyForLockedNote(
        reason: 'Confirme sua digital para trancar esta nota no cofre',
      );
      if (!mounted) return;
      if (!result.isSuccess) {
        if (result.message != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(result.message!)),
          );
        }
        return;
      }
    }

    setState(() {
      _note = _note.copyWith(isLocked: nextLocked);
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextLocked
              ? 'Nota protegida no cofre. Será exigida biometria para abri-la.'
              : 'Nota removida do cofre.',
        ),
      ),
    );
  }

  Future<void> _pickColor() async {
    if (_note.isTrashed) return;
    final String? chosen = await showNoteColorPickerSheet(
      context,
      selectedKey: _note.colorKey,
    );
    if (chosen != null && mounted) {
      setState(() {
        _note = _note.copyWith(colorKey: chosen);
      });
    }
  }

  Future<void> _openLabelsSheet() async {
    if (_note.isTrashed) return;
    final NotesController notesController = AppScope.of(context).notes;
    final TextEditingController newLabelController = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            final List<NoteLabel> allLabels = notesController.labels;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  4,
                  20,
                  MediaQuery.of(context).viewInsets.bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Marcadores',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: newLabelController,
                            textInputAction: TextInputAction.done,
                            decoration: const InputDecoration(
                              hintText: 'Criar novo marcador...',
                              isDense: true,
                            ),
                            onSubmitted: (String value) async {
                              final NoteLabel? created =
                                  await notesController.createLabel(value);
                              if (created != null) {
                                newLabelController.clear();
                                setState(() {
                                  _note = _note.copyWith(
                                    labelIds: <String>[
                                      ..._note.labelIds,
                                      created.id,
                                    ],
                                  );
                                });
                                setSheetState(() {});
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          tooltip: 'Adicionar marcador',
                          onPressed: () async {
                            final NoteLabel? created = await notesController
                                .createLabel(newLabelController.text);
                            if (created != null) {
                              newLabelController.clear();
                              setState(() {
                                _note = _note.copyWith(
                                  labelIds: <String>[
                                    ..._note.labelIds,
                                    created.id,
                                  ],
                                );
                              });
                              setSheetState(() {});
                            }
                          },
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (allLabels.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'Nenhum marcador criado ainda.',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: allLabels.length,
                          itemBuilder: (BuildContext context, int index) {
                            final NoteLabel label = allLabels[index];
                            final bool selected =
                                _note.labelIds.contains(label.id);
                            return CheckboxListTile(
                              value: selected,
                              contentPadding: EdgeInsets.zero,
                              title: Text(label.name),
                              secondary: const Icon(Icons.label_outline_rounded),
                              onChanged: (bool? checked) {
                                setState(() {
                                  final List<String> updated =
                                      List<String>.from(_note.labelIds);
                                  if (checked == true) {
                                    if (!updated.contains(label.id)) {
                                      updated.add(label.id);
                                    }
                                  } else {
                                    updated.remove(label.id);
                                  }
                                  _note = _note.copyWith(labelIds: updated);
                                });
                                setSheetState(() {});
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    newLabelController.dispose();
    if (mounted) {
      unawaited(_persistNow());
    }
  }

  Future<void> _moveToTrashAndClose() async {
    _skipSaveOnExit = true;
    _autoSaveTimer?.cancel();
    final Note current = _collectCurrentNote();
    final NotesController notes = AppScope.of(context).notes;
    await notes.moveToTrash(current);
    if (!mounted) return;
    Navigator.of(context).pop('trashed');
  }

  Future<void> _deletePermanentlyAndClose() async {
    final bool? confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog.adaptive(
        title: const Text('Excluir permanentemente?'),
        content: const Text(
          'Esta nota será removida definitivamente e não poderá ser recuperada.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      _skipSaveOnExit = true;
      _autoSaveTimer?.cancel();
      await AppScope.of(context).notes.deletePermanently(_note.id);
      if (mounted) Navigator.of(context).pop('deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Brightness brightness = theme.brightness;
    final KeepNoteColor noteColor = KeepColors.byKey(_note.colorKey);
    final Color surfaceColor = noteColor.fill(brightness);
    final Map<String, NoteLabel> labelsById = scope.notes.labelsById;
    final List<NoteLabel> assignedLabels = _note.labelIds
        .map((String id) => labelsById[id])
        .whereType<NoteLabel>()
        .toList();

    final List<ChecklistItem> uncheckedItems = _note.checklistItems
        .where((ChecklistItem i) => !i.isChecked)
        .toList();
    final List<ChecklistItem> checkedItems = _note.checklistItems
        .where((ChecklistItem i) => i.isChecked)
        .toList();

    final String editedStamp = DateFormat('dd/MM HH:mm').format(_note.updatedAt);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) async {
        if (didPop) return;
        await _persistIfNeeded();
        if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: surfaceColor,
        appBar: AppBar(
          backgroundColor: surfaceColor,
          leading: IconButton(
            tooltip: 'Voltar',
            onPressed: () async {
              await _persistIfNeeded();
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          actions: <Widget>[
            if (!_note.isTrashed) ...<Widget>[
              IconButton(
                tooltip: _note.isPinned ? 'Desafixar nota' : 'Fixar nota',
                onPressed: () {
                  setState(() {
                    _note = _note.copyWith(
                      isPinned: !_note.isPinned,
                      isArchived: false,
                    );
                  });
                },
                icon: Icon(
                  _note.isPinned
                      ? Icons.push_pin_rounded
                      : Icons.push_pin_outlined,
                  color: _note.isPinned ? scheme.primary : null,
                ),
              ),
              IconButton(
                tooltip: _note.isLocked
                    ? 'Remover do cofre biométrico'
                    : 'Trancar nota no cofre',
                onPressed: _toggleVaultLock,
                icon: Icon(
                  _note.isLocked
                      ? Icons.lock_rounded
                      : Icons.lock_open_rounded,
                  color: _note.isLocked ? scheme.primary : null,
                ),
              ),
              IconButton(
                tooltip: _note.isArchived ? 'Desarquivar' : 'Arquivar',
                onPressed: () {
                  setState(() {
                    final bool nextArchive = !_note.isArchived;
                    _note = _note.copyWith(
                      isArchived: nextArchive,
                      isPinned: nextArchive ? false : _note.isPinned,
                    );
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _note.isArchived
                            ? 'Nota movida para o arquivo.'
                            : 'Nota restaurada para a tela principal.',
                      ),
                    ),
                  );
                },
                icon: Icon(
                  _note.isArchived
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                ),
              ),
            ],
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              onSelected: (String value) async {
                switch (value) {
                  case 'labels':
                    await _openLabelsSheet();
                    break;
                  case 'duplicate':
                    final Note current = _collectCurrentNote();
                    await scope.notes.duplicateNote(current);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Cópia criada.')),
                      );
                    }
                    break;
                  case 'trash':
                    await _moveToTrashAndClose();
                    break;
                  case 'restore':
                    setState(() {
                      _note = _note.copyWith(
                        isTrashed: false,
                        clearTrashedAt: true,
                      );
                    });
                    break;
                  case 'delete':
                    await _deletePermanentlyAndClose();
                    break;
                }
              },
              itemBuilder: (BuildContext context) {
                if (_note.isTrashed) {
                  return const <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'restore',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.restore_from_trash_rounded),
                        title: Text('Restaurar nota'),
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'delete',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.delete_forever_outlined),
                        title: Text('Excluir permanentemente'),
                      ),
                    ),
                  ];
                }
                return const <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(
                    value: 'labels',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.label_outline_rounded),
                      title: Text('Mover para marcadores'),
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'duplicate',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.copy_outlined),
                      title: Text('Fazer uma cópia'),
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'trash',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline_rounded),
                      title: Text('Mover para a lixeira'),
                    ),
                  ),
                ];
              },
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            if (_note.isTrashed)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                color: scheme.errorContainer,
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Esta nota está na lixeira. Restaure para editar.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _note = _note.copyWith(
                            isTrashed: false,
                            clearTrashedAt: true,
                          );
                        });
                      },
                      child: const Text('Restaurar'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: <Widget>[
                  if (_note.isLocked)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.verified_user_rounded,
                                size: 15,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Protegida no cofre biométrico',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  TextField(
                    controller: _titleController,
                    readOnly: _note.isTrashed,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    style: theme.textTheme.headlineSmall,
                    decoration: const InputDecoration(
                      hintText: 'Título',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_note.type == NoteType.text)
                    TextField(
                      controller: _contentController,
                      readOnly: _note.isTrashed,
                      maxLines: null,
                      minLines: 8,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      style: theme.textTheme.bodyLarge,
                      decoration: const InputDecoration(
                        hintText: 'Nota',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    )
                  else ...<Widget>[
                    for (final ChecklistItem item in uncheckedItems)
                      _ChecklistEditorRow(
                        key: ValueKey<String>(item.id),
                        item: item,
                        controller: _itemControllers[item.id]!,
                        focusNode: _itemFocusNodes[item.id]!,
                        readOnly: _note.isTrashed,
                        onToggle: () => _toggleChecklistItem(item.id),
                        onOpenDetails: () => _openItemDetailsModal(item.id),
                        onRemove: () => _removeChecklistItem(item.id),
                        onSubmit: () => _addChecklistItem(),
                      ),
                    if (!_note.isTrashed)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _addChecklistItem,
                          icon: const Icon(Icons.add_rounded, size: 20),
                          label: const Text('Item da lista'),
                        ),
                      ),
                    if (checkedItems.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      const Divider(),
                      InkWell(
                        onTap: () =>
                            setState(() => _showCompleted = !_showCompleted),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                _showCompleted
                                    ? Icons.keyboard_arrow_down_rounded
                                    : Icons.keyboard_arrow_right_rounded,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${checkedItems.length} ${checkedItems.length == 1 ? "item concluído" : "itens concluídos"}',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_showCompleted)
                        for (final ChecklistItem item in checkedItems)
                          _ChecklistEditorRow(
                            key: ValueKey<String>(item.id),
                            item: item,
                            controller: _itemControllers[item.id]!,
                            focusNode: _itemFocusNodes[item.id]!,
                            readOnly: _note.isTrashed,
                            onToggle: () => _toggleChecklistItem(item.id),
                            onOpenDetails: () => _openItemDetailsModal(item.id),
                            onRemove: () => _removeChecklistItem(item.id),
                            onSubmit: () => _addChecklistItem(),
                          ),
                    ],
                  ],
                  if (assignedLabels.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: assignedLabels.map((NoteLabel label) {
                        return ActionChip(
                          label: Text(label.name),
                          avatar: const Icon(
                            Icons.label_outline_rounded,
                            size: 16,
                          ),
                          onPressed: _note.isTrashed ? null : _openLabelsSheet,
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  border: Border(
                    top: BorderSide(
                      color: noteColor.border(brightness).withValues(alpha: 0.7),
                    ),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Cor da nota',
                      onPressed: _note.isTrashed ? null : _pickColor,
                      icon: const Icon(Icons.palette_outlined),
                    ),
                    IconButton(
                      tooltip: _note.type == NoteType.checklist
                          ? 'Converter para texto'
                          : 'Converter para lista de seleção',
                      onPressed: _note.isTrashed ? null : _toggleNoteType,
                      icon: Icon(
                        _note.type == NoteType.checklist
                            ? Icons.notes_rounded
                            : Icons.check_box_outlined,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Marcadores',
                      onPressed: _note.isTrashed ? null : _openLabelsSheet,
                      icon: const Icon(Icons.label_outline_rounded),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        'Editada $editedStamp',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistDetailsModal extends StatefulWidget {
  const _ChecklistDetailsModal({
    required this.itemTitle,
    required this.initialDetails,
    required this.readOnly,
  });

  final String itemTitle;
  final String initialDetails;
  final bool readOnly;

  @override
  State<_ChecklistDetailsModal> createState() => _ChecklistDetailsModalState();
}

class _ChecklistDetailsModalState extends State<_ChecklistDetailsModal> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialDetails);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool hasInitialDetails = widget.initialDetails.trim().isNotEmpty;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Descrição do item',
              style: theme.textTheme.titleMedium,
            ),
            if (widget.itemTitle.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                widget.itemTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              readOnly: widget.readOnly,
              autofocus: !widget.readOnly,
              minLines: 5,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Escreva mais detalhes sobre este item...',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                if (!widget.readOnly && hasInitialDetails)
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(''),
                    child: const Text('Limpar'),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(widget.readOnly ? 'Fechar' : 'Cancelar'),
                ),
                if (!widget.readOnly) ...<Widget>[
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(_controller.text),
                    child: const Text('Salvar'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistEditorRow extends StatelessWidget {
  const _ChecklistEditorRow({
    super.key,
    required this.item,
    required this.controller,
    required this.focusNode,
    required this.readOnly,
    required this.onToggle,
    required this.onOpenDetails,
    required this.onRemove,
    required this.onSubmit,
  });

  final ChecklistItem item;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool readOnly;
  final VoidCallback onToggle;
  final VoidCallback onOpenDetails;
  final VoidCallback onRemove;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool hasDetails = item.hasDetails;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Checkbox(
          value: item.isChecked,
          onChanged: readOnly ? null : (_) => onToggle(),
        ),
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            readOnly: readOnly,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => onSubmit(),
            style: theme.textTheme.bodyLarge?.copyWith(
              decoration: item.isChecked ? TextDecoration.lineThrough : null,
              color: item.isChecked
                  ? scheme.onSurfaceVariant
                  : scheme.onSurface,
            ),
            decoration: const InputDecoration(
              hintText: 'Item',
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        ),
        if (!readOnly || hasDetails)
          IconButton(
            tooltip: hasDetails
                ? 'Ver ou editar descrição do item'
                : 'Adicionar descrição do item',
            onPressed: onOpenDetails,
            icon: Icon(
              hasDetails
                  ? Icons.description_rounded
                  : Icons.description_outlined,
              size: 19,
              color: hasDetails ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        if (!readOnly)
          IconButton(
            tooltip: 'Remover item',
            onPressed: onRemove,
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

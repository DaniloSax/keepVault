import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';
import 'package:keep_vault/data/services/biometric_service.dart';
import 'package:keep_vault/state/app_scope.dart';
import 'package:keep_vault/state/auth_controller.dart';
import 'package:keep_vault/state/notes_controller.dart';
import 'package:keep_vault/state/vault_lock_controller.dart';
import 'package:keep_vault/ui/screens/labels_screen.dart';
import 'package:keep_vault/ui/screens/note_editor_screen.dart';
import 'package:keep_vault/ui/screens/search_screen.dart';
import 'package:keep_vault/ui/screens/security_settings_screen.dart';
import 'package:keep_vault/ui/widgets/note_card.dart';
import 'package:keep_vault/ui/widgets/note_color_picker_sheet.dart';
import 'package:keep_vault/ui/widgets/vault_emblem.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  Future<void> _openNote(Note note) async {
    final AppScope scope = AppScope.of(context);
    if (scope.notes.isSelectionMode) {
      scope.notes.toggleNoteSelection(note.id);
      return;
    }

    if (note.isLocked && !note.isTrashed) {
      final BiometricAuthResult verification = await scope.vault
          .verifyForLockedNote(
            reason:
                'Confirme sua digital para abrir "${note.title.isEmpty ? "Nota protegida" : note.title}"',
          );
      if (!mounted) return;
      if (!verification.isSuccess) {
        if (verification.message != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(verification.message!)),
          );
        }
        return;
      }
    }

    if (!mounted) return;
    final String? action = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => NoteEditorScreen(initialNote: note),
      ),
    );

    if (action == 'trashed' && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Nota movida para a lixeira.'),
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () => scope.notes.restoreFromTrash(note),
          ),
        ),
      );
    }
  }

  Future<void> _createNewNote({
    NoteType type = NoteType.text,
    bool locked = false,
  }) async {
    final AppScope scope = AppScope.of(context);
    final Note draft = scope.notes.createDraftNote(type: type, locked: locked);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NoteEditorScreen(initialNote: draft, isNewNote: true),
      ),
    );
  }

  Future<void> _openSearch() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SearchScreen(onOpenNote: _openNote),
      ),
    );
  }

  Future<void> _openSecuritySettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const SecuritySettingsScreen(),
      ),
    );
  }

  Future<void> _openLabelsManager() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const LabelsScreen(),
      ),
    );
  }

  Future<void> _confirmEmptyTrash(NotesController notes) async {
    final bool? confirmed = await showAdaptiveDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog.adaptive(
        title: const Text('Esvaziar lixeira?'),
        content: const Text(
          'Todas as notas na lixeira serão excluídas permanentemente.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Esvaziar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await notes.emptyTrash();
    }
  }

  String _destinationTitle(NotesController notes) {
    return switch (notes.destination) {
      KeepDestination.notes => 'Pesquisar suas notas',
      KeepDestination.vault => 'Cofre biométrico',
      KeepDestination.archive => 'Arquivo',
      KeepDestination.trash => 'Lixeira',
      KeepDestination.label => notes.activeLabel?.name ?? 'Marcador',
    };
  }

  @override
  Widget build(BuildContext context) {
    final AppScope scope = AppScope.of(context);
    final NotesController notes = scope.notes;
    final VaultLockController vault = scope.vault;
    final AuthController auth = scope.auth;

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[notes, vault, auth]),
      builder: (BuildContext context, _) {
        final ThemeData theme = Theme.of(context);
        final ColorScheme scheme = theme.colorScheme;
        final double width = MediaQuery.sizeOf(context).width;
        final int gridColumns = width >= 960
            ? 4
            : width >= 640
            ? 3
            : 2;

        final List<Note> pinned = notes.pinnedVisibleNotes;
        final List<Note> others = notes.unpinnedVisibleNotes;
        final bool isEmpty = pinned.isEmpty && others.isEmpty;
        final bool showCaptureBar = notes.destination != KeepDestination.trash &&
            notes.destination != KeepDestination.archive &&
            !notes.isSelectionMode;

        return Scaffold(
          key: _scaffoldKey,
          drawer: _buildDrawer(context, notes, auth),
          appBar: notes.isSelectionMode
              ? _buildSelectionAppBar(context, notes)
              : null,
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator.adaptive(
              onRefresh: notes.refreshSilently,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: <Widget>[
                  if (!notes.isSelectionMode)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                        child: _KeepSearchPill(
                          hintText: _destinationTitle(notes),
                          isNotesHome:
                              notes.destination == KeepDestination.notes,
                          isGridLayout: notes.isGridLayout,
                          userInitials: auth.user?.initials ?? 'KV',
                          onMenuTap: () =>
                              _scaffoldKey.currentState?.openDrawer(),
                          onSearchTap: _openSearch,
                          onToggleLayout: notes.toggleLayout,
                          onLockNow: () {
                            HapticFeedback.mediumImpact();
                            vault.lockNow();
                          },
                          onAccountTap: _openSecuritySettings,
                        ),
                      ),
                    ),
                  if (notes.errorMessage != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                Icons.sync_problem_rounded,
                                size: 18,
                                color: scheme.onErrorContainer,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  notes.errorMessage!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onErrorContainer,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  notes.clearError();
                                  notes.refreshSilently();
                                },
                                child: const Text('Sincronizar'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (notes.destination == KeepDestination.trash &&
                      !isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  'Notas na lixeira podem ser restauradas ou excluídas.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => _confirmEmptyTrash(notes),
                                child: const Text('Esvaziar'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (notes.isLoading && isEmpty)
                    const SliverFillRemaining(
                      child: Center(child: CircularProgressIndicator.adaptive()),
                    )
                  else if (isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyDestinationView(
                        destination: notes.destination,
                        labelName: notes.activeLabel?.name,
                      ),
                    )
                  else ...<Widget>[
                    if (pinned.isNotEmpty) ...<Widget>[
                      _sectionHeader(context, 'Fixadas'),
                      _notesSliver(
                        notes: notes,
                        items: pinned,
                        columns: gridColumns,
                      ),
                    ],
                    if (others.isNotEmpty) ...<Widget>[
                      if (pinned.isNotEmpty) _sectionHeader(context, 'Outras'),
                      _notesSliver(
                        notes: notes,
                        items: others,
                        columns: gridColumns,
                      ),
                    ],
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: MediaQuery.paddingOf(context).bottom + 112,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          floatingActionButton: showCaptureBar
              ? FloatingActionButton(
                  tooltip: 'Nova nota',
                  onPressed: () => _createNewNote(),
                  child: const Icon(Icons.add_rounded, size: 28),
                )
              : null,
          floatingActionButtonLocation:
              FloatingActionButtonLocation.endContained,
          bottomNavigationBar: showCaptureBar
              ? _KeepBottomCaptureBar(
                  onNewTextNote: () => _createNewNote(),
                  onNewChecklist: () =>
                      _createNewNote(type: NoteType.checklist),
                  onNewLockedNote: () => _createNewNote(locked: true),
                )
              : null,
        );
      },
    );
  }

  Future<void> _openBatchLabelsSheet(
    BuildContext context,
    NotesController notes,
  ) async {
    final List<Note> selectedNotes = notes.allNotes
        .where((Note n) => notes.selectedNoteIds.contains(n.id))
        .toList();
    if (selectedNotes.isEmpty) return;

    // Track per-label desired state:
    // true = add to all selected, false = remove from all selected, null = leave unchanged.
    final Map<String, bool?> labelStates = <String, bool?>{};
    for (final NoteLabel label in notes.labels) {
      final int count = selectedNotes
          .where((Note n) => n.labelIds.contains(label.id))
          .length;
      if (count == selectedNotes.length) {
        labelStates[label.id] = true;
      } else if (count == 0) {
        labelStates[label.id] = false;
      } else {
        labelStates[label.id] = null;
      }
    }

    final bool? applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BatchLabelsModal(
        notesController: notes,
        selectedCount: selectedNotes.length,
        labelStates: labelStates,
      ),
    );

    if (applied == true && mounted) {
      final Set<String> toAdd = <String>{};
      final Set<String> toRemove = <String>{};
      labelStates.forEach((String labelId, bool? value) {
        if (value == true) {
          toAdd.add(labelId);
        } else if (value == false) {
          toRemove.add(labelId);
        }
      });

      final int count = selectedNotes.length;
      await notes.batchApplyLabelsSelected(
        addLabelIds: toAdd,
        removeLabelIds: toRemove,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              count == 1
                  ? 'Marcadores atualizados na nota.'
                  : 'Marcadores atualizados em $count notas.',
            ),
          ),
        );
      }
    }
  }

  PreferredSizeWidget _buildSelectionAppBar(
    BuildContext context,
    NotesController notes,
  ) {
    final int count = notes.selectedNoteIds.length;
    return AppBar(
      leading: IconButton(
        tooltip: 'Cancelar seleção',
        onPressed: notes.clearSelection,
        icon: const Icon(Icons.close_rounded),
      ),
      title: Text('$count'),
      actions: <Widget>[
        IconButton(
          tooltip: 'Fixar',
          onPressed: notes.batchPinSelected,
          icon: const Icon(Icons.push_pin_outlined),
        ),
        IconButton(
          tooltip: 'Mover para marcadores',
          onPressed: () => _openBatchLabelsSheet(context, notes),
          icon: const Icon(Icons.label_outline_rounded),
        ),
        IconButton(
          tooltip: 'Alterar cor',
          onPressed: () async {
            final String? color = await showNoteColorPickerSheet(
              context,
              selectedKey: 'default',
            );
            if (color != null) {
              await notes.batchColorSelected(color);
            }
          },
          icon: const Icon(Icons.palette_outlined),
        ),
        IconButton(
          tooltip: 'Trancar no cofre',
          onPressed: () => notes.batchLockSelected(lock: true),
          icon: const Icon(Icons.lock_outline_rounded),
        ),
        IconButton(
          tooltip: notes.destination == KeepDestination.archive
              ? 'Desarquivar'
              : 'Arquivar',
          onPressed: notes.batchArchiveSelected,
          icon: Icon(
            notes.destination == KeepDestination.archive
                ? Icons.unarchive_outlined
                : Icons.archive_outlined,
          ),
        ),
        IconButton(
          tooltip: 'Mover para a lixeira',
          onPressed: notes.batchTrashSelected,
          icon: const Icon(Icons.delete_outline_rounded),
        ),
      ],
    );
  }

  SliverToBoxAdapter _sectionHeader(BuildContext context, String label) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _notesSliver({
    required NotesController notes,
    required List<Note> items,
    required int columns,
  }) {
    if (!notes.isGridLayout) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (BuildContext context, int index) {
            final Note note = items[index];
            return NoteCard(
              note: note,
              labelsById: notes.labelsById,
              isSelected: notes.selectedNoteIds.contains(note.id),
              onTap: () => _openNote(note),
              onLongPress: () => notes.toggleNoteSelection(note.id),
            );
          },
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverMasonryGrid.count(
        crossAxisCount: columns,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childCount: items.length,
        itemBuilder: (BuildContext context, int index) {
          final Note note = items[index];
          return NoteCard(
            note: note,
            labelsById: notes.labelsById,
            isSelected: notes.selectedNoteIds.contains(note.id),
            onTap: () => _openNote(note),
            onLongPress: () => notes.toggleNoteSelection(note.id),
          );
        },
      ),
    );
  }

  Widget _buildDrawer(
    BuildContext context,
    NotesController notes,
    AuthController auth,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Drawer(
      backgroundColor: scheme.surfaceContainerLow,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Row(
                children: <Widget>[
                  const VaultEmblem(size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('KeepVault', style: theme.textTheme.titleLarge),
                        Text(
                          auth.user?.email ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _DrawerItem(
              icon: Icons.lightbulb_outline_rounded,
              label: 'Notas',
              selected: notes.destination == KeepDestination.notes,
              onTap: () {
                notes.selectDestination(KeepDestination.notes);
                Navigator.of(context).pop();
              },
            ),
            _DrawerItem(
              icon: Icons.lock_outline_rounded,
              label: 'Cofre (Trancadas)',
              trailing: notes.lockedNotesCount > 0
                  ? Text(
                      '${notes.lockedNotesCount}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    )
                  : null,
              selected: notes.destination == KeepDestination.vault,
              onTap: () {
                notes.selectDestination(KeepDestination.vault);
                Navigator.of(context).pop();
              },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Marcadores',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      _openLabelsManager();
                    },
                    child: const Text('Editar'),
                  ),
                ],
              ),
            ),
            for (final NoteLabel label in notes.labels)
              _DrawerItem(
                icon: Icons.label_outline_rounded,
                label: label.name,
                selected: notes.destination == KeepDestination.label &&
                    notes.selectedLabelId == label.id,
                onTap: () {
                  notes.selectDestination(
                    KeepDestination.label,
                    labelId: label.id,
                  );
                  Navigator.of(context).pop();
                },
              ),
            _DrawerItem(
              icon: Icons.add_rounded,
              label: 'Criar novo marcador',
              selected: false,
              onTap: () {
                Navigator.of(context).pop();
                _openLabelsManager();
              },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(),
            ),
            _DrawerItem(
              icon: Icons.archive_outlined,
              label: 'Arquivo',
              selected: notes.destination == KeepDestination.archive,
              onTap: () {
                notes.selectDestination(KeepDestination.archive);
                Navigator.of(context).pop();
              },
            ),
            _DrawerItem(
              icon: Icons.delete_outline_rounded,
              label: 'Lixeira',
              selected: notes.destination == KeepDestination.trash,
              onTap: () {
                notes.selectDestination(KeepDestination.trash);
                Navigator.of(context).pop();
              },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(),
            ),
            _DrawerItem(
              icon: Icons.fingerprint_rounded,
              label: 'Segurança e biometria',
              selected: false,
              onTap: () {
                Navigator.of(context).pop();
                _openSecuritySettings();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchLabelsModal extends StatefulWidget {
  const _BatchLabelsModal({
    required this.notesController,
    required this.selectedCount,
    required this.labelStates,
  });

  final NotesController notesController;
  final int selectedCount;
  final Map<String, bool?> labelStates;

  @override
  State<_BatchLabelsModal> createState() => _BatchLabelsModalState();
}

class _BatchLabelsModalState extends State<_BatchLabelsModal> {
  final TextEditingController _newLabelController = TextEditingController();

  @override
  void dispose() {
    _newLabelController.dispose();
    super.dispose();
  }

  Future<void> _createAndSelectLabel() async {
    final NoteLabel? created = await widget.notesController.createLabel(
      _newLabelController.text,
    );
    if (created != null && mounted) {
      _newLabelController.clear();
      setState(() {
        widget.labelStates[created.id] = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<NoteLabel> allLabels = widget.notesController.labels;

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
              'Mover para marcadores',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              widget.selectedCount == 1
                  ? 'Selecione os marcadores desta nota'
                  : 'Selecione os marcadores para ${widget.selectedCount} notas',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _newLabelController,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _createAndSelectLabel(),
                    decoration: const InputDecoration(
                      hintText: 'Criar novo marcador...',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Criar marcador',
                  onPressed: _createAndSelectLabel,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (allLabels.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  'Nenhum marcador criado ainda. Digite um nome acima para criar.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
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
                    final bool? currentValue = widget.labelStates[label.id];
                    return CheckboxListTile(
                      tristate: true,
                      value: currentValue,
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(Icons.label_outline_rounded),
                      title: Text(label.name),
                      onChanged: (bool? _) {
                        setState(() {
                          // Toggle deterministically: checked -> unchecked, unchecked/mixed -> checked.
                          widget.labelStates[label.id] =
                              currentValue == true ? false : true;
                        });
                      },
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancelar'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Aplicar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _KeepSearchPill extends StatelessWidget {
  const _KeepSearchPill({
    required this.hintText,
    required this.isNotesHome,
    required this.isGridLayout,
    required this.userInitials,
    required this.onMenuTap,
    required this.onSearchTap,
    required this.onToggleLayout,
    required this.onLockNow,
    required this.onAccountTap,
  });

  final String hintText;
  final bool isNotesHome;
  final bool isGridLayout;
  final String userInitials;
  final VoidCallback onMenuTap;
  final VoidCallback onSearchTap;
  final VoidCallback onToggleLayout;
  final VoidCallback onLockNow;
  final VoidCallback onAccountTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Material(
      color: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: SizedBox(
        height: 52,
        child: Row(
          children: <Widget>[
            IconButton(
              tooltip: 'Abrir menu',
              onPressed: onMenuTap,
              icon: const Icon(Icons.menu_rounded),
            ),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onSearchTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 12,
                  ),
                  child: Text(
                    hintText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: isNotesHome
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                      fontWeight:
                          isNotesHome ? FontWeight.w400 : FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: isGridLayout ? 'Visualização em lista' : 'Visualização em grade',
              onPressed: onToggleLayout,
              icon: Icon(
                isGridLayout
                    ? Icons.view_agenda_outlined
                    : Icons.grid_view_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Trancar KeepVault agora',
              onPressed: onLockNow,
              icon: Icon(
                Icons.verified_user_outlined,
                color: scheme.primary,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onAccountTap,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    child: Text(
                      userInitials,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KeepBottomCaptureBar extends StatelessWidget {
  const _KeepBottomCaptureBar({
    required this.onNewTextNote,
    required this.onNewChecklist,
    required this.onNewLockedNote,
  });

  final VoidCallback onNewTextNote;
  final VoidCallback onNewChecklist;
  final VoidCallback onNewLockedNote;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return BottomAppBar(
      color: scheme.surfaceContainer,
      elevation: 0,
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: <Widget>[
          IconButton(
            tooltip: 'Nova lista de seleção',
            onPressed: onNewChecklist,
            icon: const Icon(Icons.check_box_outlined),
          ),
          IconButton(
            tooltip: 'Nova nota trancada no cofre',
            onPressed: onNewLockedNote,
            icon: Icon(Icons.lock_outline_rounded, color: scheme.primary),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onNewTextNote,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 12,
                ),
                child: Text(
                  'Criar uma nota...',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 64),
        ],
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: ListTile(
        selected: selected,
        selectedTileColor: scheme.primaryContainer,
        selectedColor: scheme.onPrimaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        leading: Icon(icon),
        title: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}

class _EmptyDestinationView extends StatelessWidget {
  const _EmptyDestinationView({
    required this.destination,
    this.labelName,
  });

  final KeepDestination destination;
  final String? labelName;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    final (IconData icon, String title, String subtitle) = switch (destination) {
      KeepDestination.notes => (
        Icons.lightbulb_outline_rounded,
        'Suas notas aparecerão aqui',
        'Toque no botão + abaixo para registrar uma nota ou lista protegida.',
      ),
      KeepDestination.vault => (
        Icons.verified_user_outlined,
        'Nenhuma nota no cofre',
        'Ative o cadeado em qualquer nota para protegê-la com impressão digital.',
      ),
      KeepDestination.archive => (
        Icons.archive_outlined,
        'Arquivo vazio',
        'Notas arquivadas ficam guardadas aqui fora da tela principal.',
      ),
      KeepDestination.trash => (
        Icons.delete_outline_rounded,
        'Lixeira vazia',
        'Notas movidas para a lixeira ficam disponíveis para restauração.',
      ),
      KeepDestination.label => (
        Icons.label_outline_rounded,
        'Sem notas em "${labelName ?? "Marcador"}"',
        'Crie uma nova nota para associá-la automaticamente a este marcador.',
      ),
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 52, color: scheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

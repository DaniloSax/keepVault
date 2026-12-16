import 'package:material_ui/material_ui.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:keep_vault/core/theme/keep_colors.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';
import 'package:keep_vault/state/app_scope.dart';
import 'package:keep_vault/state/notes_controller.dart';
import 'package:keep_vault/ui/widgets/note_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.onOpenNote,
  });

  final Future<void> Function(Note note) onOpenNote;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _queryController = TextEditingController();

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final NotesController notes = AppScope.of(context).notes;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Brightness brightness = theme.brightness;

    return PopScope(
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (didPop) {
          notes.clearSearchFilters();
        }
      },
      child: ListenableBuilder(
        listenable: notes,
        builder: (BuildContext context, _) {
          final bool hasActiveFilter = notes.searchQuery.trim().isNotEmpty ||
              notes.colorFilter != null ||
              notes.onlyChecklistsFilter ||
              notes.onlyLockedFilter;
          final List<Note> results = notes.searchResults;

          return Scaffold(
            appBar: AppBar(
              titleSpacing: 0,
              title: TextField(
                controller: _queryController,
                autofocus: true,
                onChanged: notes.setSearchQuery,
                decoration: const InputDecoration(
                  hintText: 'Pesquisar suas notas...',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
              actions: <Widget>[
                if (hasActiveFilter)
                  IconButton(
                    tooltip: 'Limpar busca e filtros',
                    onPressed: () {
                      _queryController.clear();
                      notes.clearSearchFilters();
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
            body: CustomScrollView(
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            FilterChip(
                              selected: notes.onlyChecklistsFilter,
                              avatar: const Icon(
                                Icons.check_box_outlined,
                                size: 17,
                              ),
                              label: const Text('Listas'),
                              onSelected: (_) => notes.toggleChecklistsFilter(),
                            ),
                            FilterChip(
                              selected: notes.onlyLockedFilter,
                              avatar: const Icon(Icons.lock_outline_rounded, size: 17),
                              label: const Text('Trancadas'),
                              onSelected: (_) => notes.toggleLockedFilter(),
                            ),
                            for (final NoteLabel label in notes.labels.take(6))
                              ActionChip(
                                avatar: const Icon(
                                  Icons.label_outline_rounded,
                                  size: 16,
                                ),
                                label: Text(label.name),
                                onPressed: () {
                                  _queryController.text = label.name;
                                  notes.setSearchQuery(label.name);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 44,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: KeepColors.palette.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 8),
                            itemBuilder: (BuildContext context, int index) {
                              final KeepNoteColor color =
                                  KeepColors.palette[index];
                              final bool selected =
                                  notes.colorFilter == color.key;
                              return InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => notes.setColorFilter(color.key),
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: color.fill(brightness),
                                    border: Border.all(
                                      color: selected
                                          ? scheme.primary
                                          : color.border(brightness),
                                      width: selected ? 2.4 : 1.2,
                                    ),
                                  ),
                                  child: selected
                                      ? Icon(
                                          Icons.check_rounded,
                                          size: 18,
                                          color: scheme.primary,
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (results.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.search_off_rounded,
                              size: 44,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Nenhuma nota encontrada',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tente outro termo ou remova os filtros ativos.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      MediaQuery.paddingOf(context).bottom + 32,
                    ),
                    sliver: SliverMasonryGrid.count(
                      crossAxisCount:
                          MediaQuery.sizeOf(context).width >= 720 ? 3 : 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childCount: results.length,
                      itemBuilder: (BuildContext context, int index) {
                        final Note note = results[index];
                        return NoteCard(
                          note: note,
                          labelsById: notes.labelsById,
                          isSelected: false,
                          onTap: () => widget.onOpenNote(note),
                          onLongPress: () {},
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

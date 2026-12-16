import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/core/theme/keep_colors.dart';
import 'package:keep_vault/data/models/label.dart';
import 'package:keep_vault/data/models/note.dart';

class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.labelsById,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
  });

  final Note note;
  final Map<String, NoteLabel> labelsById;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Brightness brightness = theme.brightness;
    final KeepNoteColor noteColor = KeepColors.byKey(note.colorKey);
    final Color cardFill = noteColor.fill(brightness);
    final Color cardBorder = isSelected
        ? scheme.primary
        : noteColor.border(brightness);

    final List<NoteLabel> noteLabels = note.labelIds
        .map((String id) => labelsById[id])
        .whereType<NoteLabel>()
        .toList();

    return Semantics(
      button: true,
      selected: isSelected,
      label: note.isLocked
          ? 'Nota trancada: ${note.title.isEmpty ? "Nota protegida" : note.title}'
          : 'Nota: ${note.title.isEmpty ? note.content : note.title}',
      child: Material(
        color: cardFill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: cardBorder,
            width: isSelected ? 2.2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (note.title.trim().isNotEmpty || note.isLocked)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          note.title.trim().isNotEmpty
                              ? note.title.trim()
                              : 'Nota protegida',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      if (note.isLocked) ...<Widget>[
                        const SizedBox(width: 6),
                        _VaultPill(scheme: scheme),
                      ],
                    ],
                  ),
                if (note.isLocked) ...<Widget>[
                  const SizedBox(height: 12),
                  _RedactedVaultVeil(scheme: scheme),
                ] else if (note.type == NoteType.checklist) ...<Widget>[
                  if (note.title.trim().isNotEmpty) const SizedBox(height: 8),
                  _ChecklistPreview(items: note.checklistItems),
                ] else if (note.content.trim().isNotEmpty) ...<Widget>[
                  if (note.title.trim().isNotEmpty) const SizedBox(height: 6),
                  Text(
                    note.content.trim(),
                    maxLines: 8,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface.withValues(alpha: 0.88),
                    ),
                  ),
                ],
                if (noteLabels.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final NoteLabel label in noteLabels.take(3))
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.onSurface.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            label.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.82),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      if (noteLabels.length > 3)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.onSurface.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '+${noteLabels.length - 3}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.78),
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VaultPill extends StatelessWidget {
  const _VaultPill({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(
        Icons.lock_rounded,
        size: 13,
        color: scheme.primary,
      ),
    );
  }
}

/// Signature visual veil for locked notes: preserves card tint and title while
/// masking private content behind geometric redaction bars until biometrically verified.
class _RedactedVaultVeil extends StatelessWidget {
  const _RedactedVaultVeil({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final Color barColor = scheme.onSurface.withValues(alpha: 0.12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _bar(widthFactor: 0.92, color: barColor),
        const SizedBox(height: 6),
        _bar(widthFactor: 0.76, color: barColor),
        const SizedBox(height: 6),
        _bar(widthFactor: 0.52, color: barColor),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.fingerprint_rounded,
              size: 15,
              color: scheme.primary,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                'Toque para desbloquear',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _bar({required double widthFactor, required Color color}) {
    return FractionallySizedBox(
      widthFactor: widthFactor,
      child: Container(
        height: 8,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }
}

class _ChecklistPreview extends StatelessWidget {
  const _ChecklistPreview({required this.items});

  final List<ChecklistItem> items;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<ChecklistItem> activeItems =
        items.where((ChecklistItem i) => !i.isChecked).toList();
    final int completedCount =
        items.where((ChecklistItem i) => i.isChecked).length;

    final List<ChecklistItem> visible = activeItems.take(6).toList();
    final int hiddenActive = activeItems.length - visible.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final ChecklistItem item in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.check_box_outline_blank_rounded,
                    size: 16,
                    color: scheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        item.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.9),
                        ),
                      ),
                      if (item.hasDetails)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            item.details.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (hiddenActive > 0)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '+ $hiddenActive itens',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        if (completedCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              completedCount == 1
                  ? '+ 1 item concluído'
                  : '+ $completedCount itens concluídos',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
      ],
    );
  }
}

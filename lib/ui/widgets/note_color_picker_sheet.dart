import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/core/theme/keep_colors.dart';

Future<String?> showNoteColorPickerSheet(
  BuildContext context, {
  required String selectedKey,
}) {
  return showModalBottomSheet<String>(
    context: context,
    builder: (BuildContext sheetContext) {
      final ThemeData theme = Theme.of(sheetContext);
      final Brightness brightness = theme.brightness;
      final ColorScheme scheme = theme.colorScheme;

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Cor da nota',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: KeepColors.palette.map((KeepNoteColor color) {
                  final bool isSelected = color.key == selectedKey;
                  return Semantics(
                    label: 'Cor ${color.label}',
                    selected: isSelected,
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => Navigator.of(sheetContext).pop(color.key),
                      child: SizedBox(
                        width: 56,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: color.fill(brightness),
                                border: Border.all(
                                  color: isSelected
                                      ? scheme.primary
                                      : color.border(brightness),
                                  width: isSelected ? 2.5 : 1.2,
                                ),
                              ),
                              child: isSelected
                                  ? Icon(
                                      Icons.check_rounded,
                                      size: 22,
                                      color: scheme.primary,
                                    )
                                  : (color.key == 'default'
                                      ? Icon(
                                          Icons.format_color_reset_outlined,
                                          size: 18,
                                          color: scheme.onSurfaceVariant,
                                        )
                                      : null),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              color.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isSelected
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      );
    },
  );
}

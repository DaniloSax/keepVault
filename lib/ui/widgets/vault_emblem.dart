import 'package:material_ui/material_ui.dart';

/// Geometric KeepVault emblem combining a protective shield and note mark.
class VaultEmblem extends StatelessWidget {
  const VaultEmblem({
    super.key,
    this.size = 56,
    this.showLock = true,
  });

  final double size;
  final bool showLock;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.35),
          width: 1.2,
        ),
      ),
      child: Center(
        child: Icon(
          showLock ? Icons.verified_user_rounded : Icons.lightbulb_outline_rounded,
          size: size * 0.52,
          color: scheme.primary,
        ),
      ),
    );
  }
}

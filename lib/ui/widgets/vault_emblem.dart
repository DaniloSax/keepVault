import 'package:material_ui/material_ui.dart';

/// KeepVault brand emblem displaying the app icon inside a rounded squircle frame.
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
    final BorderRadius radius = BorderRadius.circular(size * 0.26);

    return ClipRRect(
      borderRadius: radius,
      child: Image.asset(
        'assets/icon/keepvault_icon.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: radius,
            border: Border.all(
              color: scheme.primary.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Center(
            child: Icon(
              showLock
                  ? Icons.verified_user_rounded
                  : Icons.lightbulb_outline_rounded,
              size: size * 0.52,
              color: scheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}

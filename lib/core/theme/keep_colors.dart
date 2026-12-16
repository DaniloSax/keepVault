import 'package:material_ui/material_ui.dart';

/// Curated KeepVault note tint definition with calibrated light and dark fills
/// and structural hairline borders that guarantee >= 4.5:1 foreground contrast.
@immutable
class KeepNoteColor {
  const KeepNoteColor({
    required this.key,
    required this.label,
    required this.lightFill,
    required this.lightBorder,
    required this.darkFill,
    required this.darkBorder,
  });

  final String key;
  final String label;
  final Color lightFill;
  final Color lightBorder;
  final Color darkFill;
  final Color darkBorder;

  Color fill(Brightness brightness) =>
      brightness == Brightness.dark ? darkFill : lightFill;

  Color border(Brightness brightness) =>
      brightness == Brightness.dark ? darkBorder : lightBorder;
}

class KeepColors {
  const KeepColors._();

  // Brand & structural palette
  static const Color vaultAmberLight = Color(0xFFA86F0C);
  static const Color vaultAmberDark = Color(0xFFE6B84F);
  static const Color vaultAmberContainerLight = Color(0xFFF6E7C8);
  static const Color vaultAmberContainerDark = Color(0xFF3E3016);

  static const Color lightCanvas = Color(0xFFF7F5F0);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightShell = Color(0xFFEFECE5);
  static const Color lightOutline = Color(0xFFDED9CE);
  static const Color lightInkPrimary = Color(0xFF1B1A17);
  static const Color lightInkSecondary = Color(0xFF5B574E);

  static const Color darkCanvas = Color(0xFF131417);
  static const Color darkSurface = Color(0xFF1C1E23);
  static const Color darkShell = Color(0xFF24272E);
  static const Color darkOutline = Color(0xFF333742);
  static const Color darkInkPrimary = Color(0xFFF3F1EC);
  static const Color darkInkSecondary = Color(0xFFA8A49B);

  static const List<KeepNoteColor> palette = <KeepNoteColor>[
    KeepNoteColor(
      key: 'default',
      label: 'Padrão',
      lightFill: Color(0xFFFFFFFF),
      lightBorder: Color(0xFFDED9CE),
      darkFill: Color(0xFF1C1E23),
      darkBorder: Color(0xFF333742),
    ),
    KeepNoteColor(
      key: 'coral',
      label: 'Coral',
      lightFill: Color(0xFFFCE8E6),
      lightBorder: Color(0xFFF2C6C2),
      darkFill: Color(0xFF472625),
      darkBorder: Color(0xFF693937),
    ),
    KeepNoteColor(
      key: 'peach',
      label: 'Pêssego',
      lightFill: Color(0xFFFDEFD9),
      lightBorder: Color(0xFFF2D4A7),
      darkFill: Color(0xFF4B331E),
      darkBorder: Color(0xFF6E4C2D),
    ),
    KeepNoteColor(
      key: 'sand',
      label: 'Areia',
      lightFill: Color(0xFFFBF4D5),
      lightBorder: Color(0xFFEBDCA0),
      darkFill: Color(0xFF453C1D),
      darkBorder: Color(0xFF66582C),
    ),
    KeepNoteColor(
      key: 'mint',
      label: 'Menta',
      lightFill: Color(0xFFE2F4EA),
      lightBorder: Color(0xFFB9E0CB),
      darkFill: Color(0xFF1E3E30),
      darkBorder: Color(0xFF2F5E4A),
    ),
    KeepNoteColor(
      key: 'sage',
      label: 'Sálvia',
      lightFill: Color(0xFFE3F2F0),
      lightBorder: Color(0xFFBBDCD8),
      darkFill: Color(0xFF1F3B3A),
      darkBorder: Color(0xFF305A58),
    ),
    KeepNoteColor(
      key: 'fog',
      label: 'Névoa',
      lightFill: Color(0xFFE6F0FA),
      lightBorder: Color(0xFFC0D7F0),
      darkFill: Color(0xFF203247),
      darkBorder: Color(0xFF324D6D),
    ),
    KeepNoteColor(
      key: 'storm',
      label: 'Tempestade',
      lightFill: Color(0xFFEAE8F9),
      lightBorder: Color(0xFFCBC6EE),
      darkFill: Color(0xFF2D2948),
      darkBorder: Color(0xFF443E6B),
    ),
    KeepNoteColor(
      key: 'dusk',
      label: 'Crepúsculo',
      lightFill: Color(0xFFF4E7F5),
      lightBorder: Color(0xFFDFC2E1),
      darkFill: Color(0xFF402743),
      darkBorder: Color(0xFF5F3B63),
    ),
    KeepNoteColor(
      key: 'blossom',
      label: 'Flor',
      lightFill: Color(0xFFFCE7F0),
      lightBorder: Color(0xFFF0C1D5),
      darkFill: Color(0xFF492536),
      darkBorder: Color(0xFF6C3851),
    ),
  ];

  static KeepNoteColor byKey(String key) {
    for (final KeepNoteColor color in palette) {
      if (color.key == key) return color;
    }
    return palette.first;
  }
}

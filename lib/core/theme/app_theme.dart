import 'package:material_ui/material_ui.dart';
import 'package:keep_vault/core/theme/keep_colors.dart';

class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    const ColorScheme scheme = ColorScheme(
      brightness: Brightness.light,
      primary: KeepColors.vaultAmberLight,
      onPrimary: Colors.white,
      primaryContainer: KeepColors.vaultAmberContainerLight,
      onPrimaryContainer: Color(0xFF362200),
      secondary: Color(0xFF5C5343),
      onSecondary: Colors.white,
      secondaryContainer: KeepColors.lightShell,
      onSecondaryContainer: KeepColors.lightInkPrimary,
      tertiary: Color(0xFF2D6A4F),
      onTertiary: Colors.white,
      tertiaryContainer: Color(0xFFD6F0E2),
      onTertiaryContainer: Color(0xFF0A2E1E),
      error: Color(0xFFB91C1C),
      onError: Colors.white,
      errorContainer: Color(0xFFFEE2E2),
      onErrorContainer: Color(0xFF7F1D1D),
      surface: KeepColors.lightCanvas,
      onSurface: KeepColors.lightInkPrimary,
      surfaceContainerLowest: KeepColors.lightSurface,
      surfaceContainerLow: Color(0xFFF4F1EB),
      surfaceContainer: KeepColors.lightShell,
      surfaceContainerHigh: Color(0xFFE8E4DB),
      surfaceContainerHighest: Color(0xFFE0DBD0),
      onSurfaceVariant: KeepColors.lightInkSecondary,
      outline: KeepColors.lightOutline,
      outlineVariant: Color(0xFFE8E3D9),
      shadow: Color(0x1F1B1A17),
      scrim: Color(0x661B1A17),
      inverseSurface: KeepColors.darkSurface,
      onInverseSurface: KeepColors.darkInkPrimary,
      inversePrimary: KeepColors.vaultAmberDark,
    );

    return _buildTheme(scheme);
  }

  static ThemeData dark() {
    const ColorScheme scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: KeepColors.vaultAmberDark,
      onPrimary: Color(0xFF241800),
      primaryContainer: KeepColors.vaultAmberContainerDark,
      onPrimaryContainer: Color(0xFFF8DFA4),
      secondary: Color(0xFFC9C1B3),
      onSecondary: Color(0xFF25211A),
      secondaryContainer: KeepColors.darkShell,
      onSecondaryContainer: KeepColors.darkInkPrimary,
      tertiary: Color(0xFF6DD3A4),
      onTertiary: Color(0xFF072B1C),
      tertiaryContainer: Color(0xFF194231),
      onTertiaryContainer: Color(0xFFC5F2DD),
      error: Color(0xFFF87171),
      onError: Color(0xFF450A0A),
      errorContainer: Color(0xFF5C1919),
      onErrorContainer: Color(0xFFFECACA),
      surface: KeepColors.darkCanvas,
      onSurface: KeepColors.darkInkPrimary,
      surfaceContainerLowest: Color(0xFF0F1013),
      surfaceContainerLow: KeepColors.darkSurface,
      surfaceContainer: KeepColors.darkShell,
      surfaceContainerHigh: Color(0xFF2B2F38),
      surfaceContainerHighest: Color(0xFF343944),
      onSurfaceVariant: KeepColors.darkInkSecondary,
      outline: KeepColors.darkOutline,
      outlineVariant: Color(0xFF292D36),
      shadow: Color(0x66000000),
      scrim: Color(0x99000000),
      inverseSurface: KeepColors.lightSurface,
      onInverseSurface: KeepColors.lightInkPrimary,
      inversePrimary: KeepColors.vaultAmberLight,
    );

    return _buildTheme(scheme);
  }

  static ThemeData _buildTheme(ColorScheme scheme) {
    final bool isDark = scheme.brightness == Brightness.dark;
    final TextTheme baseText = isDark
        ? Typography.material2021().white
        : Typography.material2021().black;

    final TextTheme textTheme = baseText.copyWith(
      headlineSmall: baseText.headlineSmall?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: scheme.onSurface,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: scheme.onSurface,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: scheme.onSurface,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(
        height: 1.45,
        color: scheme.onSurface,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(
        height: 1.4,
        color: scheme.onSurface,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: textTheme,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outline, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.error),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: BorderSide(color: scheme.outline),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        showDragHandle: true,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
    );
  }
}

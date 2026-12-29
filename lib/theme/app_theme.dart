import 'package:material_ui/material_ui.dart';

/// Cybersecurity color tokens for Privacy Guard across Dark and Light themes.
abstract final class AppColors {
  // Dark palette (Liquid Glass: Deep Charcoal, Smoky Grey, Muted Navy & Lavender)
  static const Color darkBackground = Color(0xFF070A12);
  static const Color darkSurface = Color(0xFF121828);
  static const Color darkSurfaceElevated = Color(0xFF192238);
  static const Color darkSurfaceHighlight = Color(0xFF222D4A);
  static const Color darkOutline = Color(0x33FFFFFF);
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFFCBD5E1);
  static const Color darkTextMuted = Color(0xFF8C9BB5);

  // Light palette (Crisp Ice Slate, Navy Blue, Electric Blue & Cyan)
  static const Color lightBackground = Color(0xFFF2F6FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFE7EFFA);
  static const Color lightSurfaceHighlight = Color(0xFFDCE8F8);
  static const Color lightOutline = Color(0xFFCBD9EC);
  static const Color lightTextPrimary = Color(0xFF0B1730);
  static const Color lightTextSecondary = Color(0xFF334155);
  static const Color lightTextMuted = Color(0xFF64748B);

  // Shared brand & semantic accents
  static const Color primaryDark = Color(0xFF4FD1FF);
  static const Color primaryLight = Color(0xFF0284C7);
  static const Color electricBlue = Color(0xFF2563EB);
  static const Color accentPurple = Color(0xFF7C3AED);
  static const Color accentPurpleSoft = Color(0xFFA78BFA);

  static const Color protected = Color(0xFF10B981);
  static const Color protectedDark = Color(0xFF34D399);
  static const Color warning = Color(0xFFD97706);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerDark = Color(0xFFF87171);

  // Legacy aliases kept for semantic color access
  static const Color primary = primaryDark;
  static const Color onPrimary = Color(0xFF041122);
  static const Color surfaceHighlight = darkSurfaceHighlight;
  static const Color surfaceElevated = darkSurfaceElevated;
  static const Color surface = darkSurface;
  static const Color background = darkBackground;
  static const Color outline = darkOutline;
  static const Color textPrimary = darkTextPrimary;
  static const Color textSecondary = darkTextSecondary;
  static const Color textMuted = darkTextMuted;
}

/// Consistent spacing and corner-radius tokens.
abstract final class AppTokens {
  static const double cardRadius = 22;
  static const double innerRadius = 14;
  static const double pagePadding = 20;
  static const double sectionGap = 24;
  static const double itemGap = 12;
}

/// Helper extension for clean, theme-aware colors across Dark and Light modes.
extension ThemeColorsX on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  ColorScheme get colors => Theme.of(this).colorScheme;

  Color get textPrimary => colors.onSurface;
  Color get textSecondary => colors.onSurfaceVariant;
  Color get textMuted =>
      isDark ? AppColors.darkTextMuted : AppColors.lightTextMuted;

  Color get surfaceCard => colors.surface;
  Color get surfaceElevated => isDark
      ? AppColors.darkSurfaceElevated
      : AppColors.lightSurfaceElevated;
  Color get surfaceHighlight => isDark
      ? AppColors.darkSurfaceHighlight
      : AppColors.lightSurfaceHighlight;

  Color get protectedColor =>
      isDark ? AppColors.protectedDark : AppColors.protected;
  Color get warningColor =>
      isDark ? AppColors.warningDark : AppColors.warning;
  Color get dangerColor =>
      isDark ? AppColors.dangerDark : AppColors.danger;
  Color get purpleAccent =>
      isDark ? AppColors.accentPurpleSoft : AppColors.accentPurple;
}

/// Material Design 3 Dark and Light themes for Privacy Guard.
abstract final class AppTheme {
  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary: AppColors.primaryDark,
      onPrimary: Color(0xFF041122),
      primaryContainer: Color(0xFF123960),
      onPrimaryContainer: AppColors.darkTextPrimary,
      secondary: AppColors.accentPurpleSoft,
      onSecondary: Color(0xFF0B1730),
      tertiary: AppColors.protectedDark,
      surface: AppColors.darkSurface,
      onSurface: AppColors.darkTextPrimary,
      onSurfaceVariant: AppColors.darkTextSecondary,
      error: AppColors.dangerDark,
      onError: Color(0xFF041122),
      outline: AppColors.darkOutline,
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: AppColors.darkBackground,
      brightness: Brightness.dark,
      navIndicator: AppColors.accentPurple.withValues(alpha: 0.22),
      navSelected: AppColors.primaryDark,
      navUnselected: AppColors.darkTextMuted,
      chipBg: AppColors.darkSurfaceElevated,
      chipSelected: AppColors.accentPurple.withValues(alpha: 0.22),
      inputFill: AppColors.darkSurfaceElevated,
    );
  }

  static ThemeData get lightTheme {
    const colorScheme = ColorScheme.light(
      primary: AppColors.primaryLight,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFD8EEFF),
      onPrimaryContainer: AppColors.lightTextPrimary,
      secondary: AppColors.accentPurple,
      onSecondary: Colors.white,
      tertiary: AppColors.protected,
      surface: AppColors.lightSurface,
      onSurface: AppColors.lightTextPrimary,
      onSurfaceVariant: AppColors.lightTextSecondary,
      error: AppColors.danger,
      onError: Colors.white,
      outline: AppColors.lightOutline,
    );

    return _buildTheme(
      colorScheme: colorScheme,
      scaffoldBackground: AppColors.lightBackground,
      brightness: Brightness.light,
      navIndicator: AppColors.primaryLight.withValues(alpha: 0.14),
      navSelected: AppColors.primaryLight,
      navUnselected: AppColors.lightTextMuted,
      chipBg: AppColors.lightSurfaceElevated,
      chipSelected: AppColors.primaryLight.withValues(alpha: 0.15),
      inputFill: AppColors.lightSurface,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required Color scaffoldBackground,
    required Brightness brightness,
    required Color navIndicator,
    required Color navSelected,
    required Color navUnselected,
    required Color chipBg,
    required Color chipSelected,
    required Color inputFill,
  }) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.cardRadius),
          side: BorderSide(color: colorScheme.outline, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surface,
        indicatorColor: navIndicator,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? navSelected : navUnselected,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected ? navSelected : navUnselected,
            size: isSelected ? 24 : 22,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: chipBg,
        selectedColor: chipSelected,
        side: BorderSide(color: colorScheme.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        labelStyle: TextStyle(
          color: colorScheme.onSurfaceVariant,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.error),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colorScheme.surface,
        contentTextStyle: TextStyle(color: colorScheme.onSurface),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colorScheme.outline),
        ),
      ),
    );
  }
}

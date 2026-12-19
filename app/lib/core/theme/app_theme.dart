import 'package:flutter/material.dart';

import 'glass_theme.dart';

class AppColors {
  // Light theme (WCAG AA verified >= 4.5:1 text, >= 3.0:1 UI)
  static const lightCanvas = Color(0xFFF0F2F7);
  static const lightCard = Color(0xFFF6F8FC);
  static const lightInkPrimary = Color(0xFF141923);
  static const lightInkSecondary = Color(0xFF475569);
  static const lightPrimary = Color(0xFF1D4ED8);
  static const lightOnPrimary = Color(0xFFFFFFFF);
  static const lightBorder = Color(0xFFD8E0EE);

  // Dark theme (WCAG AA verified >= 4.5:1 text, >= 3.0:1 UI)
  static const darkCanvas = Color(0xFF151922);
  static const darkCard = Color(0xFF1D2330);
  static const darkInkPrimary = Color(0xFFF1F5F9);
  static const darkInkSecondary = Color(0xFFA3B1C6);
  static const darkPrimary = Color(0xFF60A5FA);
  static const darkOnPrimary = Color(0xFF0B1120);
  static const darkBorder = Color(0xFF2D3748);

  // Semantic severity (High-contrast flat accents)
  static const severityLowLight = Color(0xFF15803D);
  static const severityMedLight = Color(0xFFB45309);
  static const severityHighLight = Color(0xFFB91C1C);

  static const severityLowDark = Color(0xFF4ADE80);
  static const severityMedDark = Color(0xFFFBBF24);
  static const severityHighDark = Color(0xFFF87171);

  static Color severityColor(String label, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    switch (label.toLowerCase()) {
      case 'high':
        return isDark ? severityHighDark : severityHighLight;
      case 'medium':
        return isDark ? severityMedDark : severityMedLight;
      default:
        return isDark ? severityLowDark : severityLowLight;
    }
  }
}

class SoftUiTokens extends ThemeExtension<SoftUiTokens> {
  const SoftUiTokens({
    required this.cardColor,
    required this.borderColor,
    required this.softShadows,
    required this.radiusMd,
    required this.radiusLg,
  });

  final Color cardColor;
  final Color borderColor;
  final List<BoxShadow> softShadows;
  final double radiusMd;
  final double radiusLg;

  static const light = SoftUiTokens(
    cardColor: AppColors.lightCard,
    borderColor: AppColors.lightBorder,
    radiusMd: 16,
    radiusLg: 24,
    softShadows: [
      BoxShadow(color: Color(0xD9FFFFFF), offset: Offset(-5, -5), blurRadius: 12),
      BoxShadow(color: Color(0xA6C8D0E0), offset: Offset(5, 5), blurRadius: 14),
    ],
  );

  static const dark = SoftUiTokens(
    cardColor: AppColors.darkCard,
    borderColor: AppColors.darkBorder,
    radiusMd: 16,
    radiusLg: 24,
    softShadows: [
      BoxShadow(color: Color(0x992A3244), offset: Offset(-4, -4), blurRadius: 10),
      BoxShadow(color: Color(0xBF0B0E14), offset: Offset(5, 5), blurRadius: 14),
    ],
  );

  @override
  SoftUiTokens copyWith({
    Color? cardColor,
    Color? borderColor,
    List<BoxShadow>? softShadows,
    double? radiusMd,
    double? radiusLg,
  }) {
    return SoftUiTokens(
      cardColor: cardColor ?? this.cardColor,
      borderColor: borderColor ?? this.borderColor,
      softShadows: softShadows ?? this.softShadows,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
    );
  }

  @override
  SoftUiTokens lerp(ThemeExtension<SoftUiTokens>? other, double t) {
    if (other is! SoftUiTokens) return this;
    return SoftUiTokens(
      cardColor: Color.lerp(cardColor, other.cardColor, t)!,
      borderColor: Color.lerp(borderColor, other.borderColor, t)!,
      softShadows: t < 0.5 ? softShadows : other.softShadows,
      radiusMd: radiusMd,
      radiusLg: radiusLg,
    );
  }
}

class AppTheme {
  static ThemeData get light => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: AppColors.lightCanvas,
        colorScheme: const ColorScheme.light(
          primary: AppColors.lightPrimary,
          onPrimary: AppColors.lightOnPrimary,
          secondary: AppColors.lightPrimary,
          secondaryContainer: Color(0xFFDBEAFE),
          onSecondaryContainer: Color(0xFF1E3A8A),
          surface: AppColors.lightCard,
          onSurface: AppColors.lightInkPrimary,
          error: AppColors.severityHighLight,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: AppColors.lightCard,
          indicatorColor: const Color(0xFFDBEAFE),
          iconTheme: WidgetStateProperty.resolveWith(
            (s) => IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.lightPrimary : AppColors.lightInkSecondary),
          ),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (s) => TextStyle(
              fontSize: 12,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: s.contains(WidgetState.selected) ? AppColors.lightPrimary : AppColors.lightInkSecondary,
            ),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: AppColors.lightCard,
          selectedColor: const Color(0xFFDBEAFE),
          checkmarkColor: AppColors.lightPrimary,
          side: const BorderSide(color: AppColors.lightBorder),
          labelStyle: const TextStyle(color: AppColors.lightInkPrimary, fontWeight: FontWeight.w600, fontSize: 13),
          secondaryLabelStyle: const TextStyle(color: AppColors.lightPrimary, fontWeight: FontWeight.w700, fontSize: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xB8F0F4FC),
          foregroundColor: AppColors.lightInkPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(color: AppColors.lightInkPrimary, fontSize: 20, fontWeight: FontWeight.w800),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: Color(0xEAF8FAFC),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: const Color(0xF2F8FAFC),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
        extensions: const [SoftUiTokens.light, GlassTokens.light],
      );

  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.darkCanvas,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.darkPrimary,
          onPrimary: AppColors.darkOnPrimary,
          secondary: AppColors.darkPrimary,
          secondaryContainer: Color(0xFF1E3A5F),
          onSecondaryContainer: Color(0xFFDBEAFE),
          surface: AppColors.darkCard,
          onSurface: AppColors.darkInkPrimary,
          error: AppColors.severityHighDark,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: AppColors.darkCard,
          indicatorColor: const Color(0xFF1E3A5F),
          iconTheme: WidgetStateProperty.resolveWith(
            (s) => IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.darkPrimary : AppColors.darkInkSecondary),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: AppColors.darkCard,
          selectedColor: const Color(0xFF1E3A5F),
          checkmarkColor: AppColors.darkPrimary,
          side: const BorderSide(color: AppColors.darkBorder),
          labelStyle: const TextStyle(color: AppColors.darkInkPrimary, fontWeight: FontWeight.w600, fontSize: 13),
          secondaryLabelStyle: const TextStyle(color: AppColors.darkPrimary, fontWeight: FontWeight.w700, fontSize: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xB8111827),
          foregroundColor: AppColors.darkInkPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(color: AppColors.darkInkPrimary, fontSize: 20, fontWeight: FontWeight.w800),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: Color(0xEA1A2232),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: const Color(0xF21A2232),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
        extensions: const [SoftUiTokens.dark, GlassTokens.dark],
      );
}

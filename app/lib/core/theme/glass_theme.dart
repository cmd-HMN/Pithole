import 'package:flutter/material.dart';

/// Centralized iOS-inspired Liquid Glass design tokens.
/// Change colours, radii, blur sigmas, and spacing here to tune the whole app.
@immutable
class GlassTokens extends ThemeExtension<GlassTokens> {
  const GlassTokens({
    required this.surfaceTint,
    required this.surfaceStrongTint,
    required this.listTileTint,
    required this.opaqueFallback,
    required this.borderColor,
    required this.specularTop,
    required this.specularBottom,
    required this.ambientTop,
    required this.ambientMid,
    required this.ambientBottom,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.accent,
    required this.onAccent,
    required this.blurBar,
    required this.blurSheet,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusPill,
    required this.spaceXs,
    required this.spaceSm,
    required this.spaceMd,
    required this.spaceLg,
    required this.shadows,
  });

  final Color surfaceTint;
  final Color surfaceStrongTint;
  final Color listTileTint;
  final Color opaqueFallback;
  final Color borderColor;
  final Color specularTop;
  final Color specularBottom;
  final Color ambientTop;
  final Color ambientMid;
  final Color ambientBottom;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color accent;
  final Color onAccent;
  final double blurBar;
  final double blurSheet;
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double radiusPill;
  final double spaceXs;
  final double spaceSm;
  final double spaceMd;
  final double spaceLg;
  final List<BoxShadow> shadows;

  static const light = GlassTokens(
    surfaceTint: Color(0xB8FFFFFF), // 72% white frosted glass
    surfaceStrongTint: Color(0xD9F8FAFC), // 85% white for high-contrast controls
    listTileTint: Color(0xCCF8FAFC), // 80% white, NO blur inside long lists
    opaqueFallback: Color(0xFFF6F8FC),
    borderColor: Color(0xCCFFFFFF),
    specularTop: Color(0x66FFFFFF),
    specularBottom: Color(0x14FFFFFF),
    ambientTop: Color(0xFFE7EFFD),
    ambientMid: Color(0xFFF2F5FA),
    ambientBottom: Color(0xFFE9EEF8),
    inkPrimary: Color(0xFF0F172A),
    inkSecondary: Color(0xFF334155),
    accent: Color(0xFF1D4ED8),
    onAccent: Color(0xFFFFFFFF),
    blurBar: 14.0,
    blurSheet: 20.0,
    radiusSm: 14.0,
    radiusMd: 20.0,
    radiusLg: 28.0,
    radiusPill: 999.0,
    spaceXs: 6.0,
    spaceSm: 10.0,
    spaceMd: 16.0,
    spaceLg: 24.0,
    shadows: [
      BoxShadow(color: Color(0x180F172A), blurRadius: 24, offset: Offset(0, 10)),
      BoxShadow(color: Color(0x0D0F172A), blurRadius: 6, offset: Offset(0, 2)),
    ],
  );

  static const dark = GlassTokens(
    surfaceTint: Color(0x9E161E2E), // 62% slate frosted glass
    surfaceStrongTint: Color(0xCC1B2436), // 80% slate for high-contrast controls
    listTileTint: Color(0xBF1A2232), // 75% slate, NO blur inside long lists
    opaqueFallback: Color(0xFF1B2230),
    borderColor: Color(0x38FFFFFF),
    specularTop: Color(0x2EFFFFFF),
    specularBottom: Color(0x06FFFFFF),
    ambientTop: Color(0xFF0B1120),
    ambientMid: Color(0xFF111827),
    ambientBottom: Color(0xFF0D1526),
    inkPrimary: Color(0xFFF8FAFC),
    inkSecondary: Color(0xFFCBD5E1),
    accent: Color(0xFF60A5FA),
    onAccent: Color(0xFF0B1120),
    blurBar: 14.0,
    blurSheet: 20.0,
    radiusSm: 14.0,
    radiusMd: 20.0,
    radiusLg: 28.0,
    radiusPill: 999.0,
    spaceXs: 6.0,
    spaceSm: 10.0,
    spaceMd: 16.0,
    spaceLg: 24.0,
    shadows: [
      BoxShadow(color: Color(0x52000000), blurRadius: 26, offset: Offset(0, 12)),
      BoxShadow(color: Color(0x2E000000), blurRadius: 6, offset: Offset(0, 2)),
    ],
  );

  static GlassTokens of(BuildContext context) {
    final ext = Theme.of(context).extension<GlassTokens>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  GlassTokens copyWith({
    Color? surfaceTint,
    Color? surfaceStrongTint,
    Color? listTileTint,
    Color? opaqueFallback,
    Color? borderColor,
    Color? specularTop,
    Color? specularBottom,
    Color? ambientTop,
    Color? ambientMid,
    Color? ambientBottom,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? accent,
    Color? onAccent,
    double? blurBar,
    double? blurSheet,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusPill,
    double? spaceXs,
    double? spaceSm,
    double? spaceMd,
    double? spaceLg,
    List<BoxShadow>? shadows,
  }) {
    return GlassTokens(
      surfaceTint: surfaceTint ?? this.surfaceTint,
      surfaceStrongTint: surfaceStrongTint ?? this.surfaceStrongTint,
      listTileTint: listTileTint ?? this.listTileTint,
      opaqueFallback: opaqueFallback ?? this.opaqueFallback,
      borderColor: borderColor ?? this.borderColor,
      specularTop: specularTop ?? this.specularTop,
      specularBottom: specularBottom ?? this.specularBottom,
      ambientTop: ambientTop ?? this.ambientTop,
      ambientMid: ambientMid ?? this.ambientMid,
      ambientBottom: ambientBottom ?? this.ambientBottom,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      blurBar: blurBar ?? this.blurBar,
      blurSheet: blurSheet ?? this.blurSheet,
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      radiusPill: radiusPill ?? this.radiusPill,
      spaceXs: spaceXs ?? this.spaceXs,
      spaceSm: spaceSm ?? this.spaceSm,
      spaceMd: spaceMd ?? this.spaceMd,
      spaceLg: spaceLg ?? this.spaceLg,
      shadows: shadows ?? this.shadows,
    );
  }

  @override
  GlassTokens lerp(ThemeExtension<GlassTokens>? other, double t) {
    if (other is! GlassTokens) return this;
    return GlassTokens(
      surfaceTint: Color.lerp(surfaceTint, other.surfaceTint, t)!,
      surfaceStrongTint: Color.lerp(surfaceStrongTint, other.surfaceStrongTint, t)!,
      listTileTint: Color.lerp(listTileTint, other.listTileTint, t)!,
      opaqueFallback: Color.lerp(opaqueFallback, other.opaqueFallback, t)!,
      borderColor: Color.lerp(borderColor, other.borderColor, t)!,
      specularTop: Color.lerp(specularTop, other.specularTop, t)!,
      specularBottom: Color.lerp(specularBottom, other.specularBottom, t)!,
      ambientTop: Color.lerp(ambientTop, other.ambientTop, t)!,
      ambientMid: Color.lerp(ambientMid, other.ambientMid, t)!,
      ambientBottom: Color.lerp(ambientBottom, other.ambientBottom, t)!,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      blurBar: blurBar + (other.blurBar - blurBar) * t,
      blurSheet: blurSheet + (other.blurSheet - blurSheet) * t,
      radiusSm: radiusSm + (other.radiusSm - radiusSm) * t,
      radiusMd: radiusMd + (other.radiusMd - radiusMd) * t,
      radiusLg: radiusLg + (other.radiusLg - radiusLg) * t,
      radiusPill: radiusPill + (other.radiusPill - radiusPill) * t,
      spaceXs: spaceXs + (other.spaceXs - spaceXs) * t,
      spaceSm: spaceSm + (other.spaceSm - spaceSm) * t,
      spaceMd: spaceMd + (other.spaceMd - spaceMd) * t,
      spaceLg: spaceLg + (other.spaceLg - spaceLg) * t,
      shadows: t < 0.5 ? shadows : other.shadows,
    );
  }
}

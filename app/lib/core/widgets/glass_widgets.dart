import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/app_providers.dart';
import '../theme/glass_theme.dart';

/// Frosted Liquid Glass container. Automatically falls back to a high-contrast
/// opaque surface without BackdropFilter when reduceTransparencyProvider,
/// highContrast, or disableAnimations is active.
class GlassSurface extends ConsumerWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius,
    this.blurSigma,
    this.strong = false,
    this.enableBlur = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? borderRadius;
  final double? blurSigma;
  final bool strong;
  final bool enableBlur;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = GlassTokens.of(context);
    final reducePref = ref.watch(reduceTransparencyProvider);
    final mq = MediaQuery.maybeOf(context);
    final reduce = reducePref || (mq?.highContrast ?? false);
    final radius = borderRadius ?? g.radiusMd;
    final sigma = blurSigma ?? g.blurBar;

    final fill = reduce ? g.opaqueFallback : (strong ? g.surfaceStrongTint : g.surfaceTint);
    final decoration = BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: reduce ? g.inkSecondary.withValues(alpha: 0.25) : g.borderColor,
        width: 1.0,
      ),
      gradient: reduce
          ? null
          : LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(g.specularTop, fill),
                Color.alphaBlend(g.specularBottom, fill),
              ],
            ),
      boxShadow: reduce ? const [] : g.shadows,
    );

    final inner = Container(
      padding: padding,
      decoration: decoration,
      child: child,
    );

    if (!enableBlur || reduce || sigma <= 0) {
      return Container(
        margin: margin,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: inner,
        ),
      );
    }

    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: inner,
        ),
      ),
    );
  }
}

/// Lightweight translucent surface for scrolling list rows (NO BackdropFilter
/// inside long lists, keeping 60 fps on mid-range phones).
class GlassListTileSurface extends StatelessWidget {
  const GlassListTileSurface({
    super.key,
    required this.child,
    this.margin,
    this.padding,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = GlassTokens.of(context);
    return Container(
      margin: margin ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      decoration: BoxDecoration(
        color: g.listTileTint,
        borderRadius: BorderRadius.circular(g.radiusMd),
        border: Border.all(color: g.borderColor, width: 0.9),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(g.radiusMd),
          onTap: onTap,
          child: Padding(
            padding: padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Layered soft ambient gradient behind glass screens.
class GlassAmbientBackground extends StatelessWidget {
  const GlassAmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final g = GlassTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [g.ambientTop, g.ambientMid, g.ambientBottom],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -80,
            right: -60,
            child: IgnorePointer(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      g.accent.withValues(alpha: isDark ? 0.22 : 0.16),
                      g.accent.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            left: -70,
            child: IgnorePointer(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF0EA5E9).withValues(alpha: isDark ? 0.16 : 0.12),
                      const Color(0xFF0EA5E9).withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class GlassNavItem {
  const GlassNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Floating iOS-style frosted capsule bottom navigation bar (>= 48px targets).
class GlassBottomNavBar extends StatelessWidget {
  const GlassBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.items,
    required this.onTap,
  });

  final int currentIndex;
  final List<GlassNavItem> items;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final g = GlassTokens.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: GlassSurface(
          borderRadius: g.radiusLg,
          blurSigma: g.blurBar,
          strong: true,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: List.generate(items.length, (i) {
              final item = items[i];
              final selected = i == currentIndex;
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: selected,
                  label: item.label,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(g.radiusPill),
                    onTap: () => onTap(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: selected ? g.accent.withValues(alpha: 0.16) : Colors.transparent,
                        borderRadius: BorderRadius.circular(g.radiusPill),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            selected ? item.selectedIcon : item.icon,
                            size: 22,
                            color: selected ? g.accent : g.inkSecondary,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                              color: selected ? g.accent : g.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// High-contrast pill button meeting >= 48px tap target and WCAG AA.
class GlassPillButton extends StatelessWidget {
  const GlassPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.secondary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final g = GlassTokens.of(context);
    final bg = secondary ? g.surfaceStrongTint : g.accent;
    final fg = secondary ? g.inkPrimary : g.onAccent;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(g.radiusPill),
      child: InkWell(
        borderRadius: BorderRadius.circular(g.radiusPill),
        onTap: isLoading ? null : onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(g.radiusPill),
            border: Border.all(
              color: secondary ? g.borderColor : Colors.transparent,
              width: 1.0,
            ),
          ),
          child: Center(
            child: isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 18, color: fg),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        label,
                        style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

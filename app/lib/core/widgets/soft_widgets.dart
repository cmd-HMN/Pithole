import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/glass_theme.dart';

class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(vertical: 12),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: content,
      ),
    );
  }
}

class SoftButton extends StatelessWidget {
  const SoftButton({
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
    final cs = Theme.of(context).colorScheme;
    final child = isLoading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: secondary ? g.inkPrimary : g.onAccent,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ],
          );

    if (secondary) {
      return SizedBox(
        height: 48,
        width: double.infinity,
        child: OutlinedButton(
          onPressed: isLoading ? null : onPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: g.surfaceStrongTint,
            foregroundColor: g.inkPrimary,
            side: BorderSide(color: cs.primary.withValues(alpha: 0.45), width: 1.2),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(g.radiusPill)),
          ),
          child: child,
        ),
      );
    }
    return SizedBox(
      height: 48,
      width: double.infinity,
      child: FilledButton(
        onPressed: isLoading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: g.accent,
          foregroundColor: g.onAccent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(g.radiusPill)),
        ),
        child: child,
      ),
    );
  }
}

class SoftTextField extends StatelessWidget {
  const SoftTextField({
    super.key,
    required this.controller,
    required this.label,
    this.obscureText = false,
    this.keyboardType,
    this.validator,
    this.maxLines = 1,
    this.prefixIcon,
  });

  final TextEditingController controller;
  final String label;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final int maxLines;
  final IconData? prefixIcon;

  @override
  Widget build(BuildContext context) {
    final g = GlassTokens.of(context);
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      validator: validator,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: prefixIcon != null ? Icon(prefixIcon) : null,
        filled: true,
        fillColor: g.surfaceStrongTint,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(g.radiusMd),
          borderSide: BorderSide(color: g.borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(g.radiusMd),
          borderSide: BorderSide(color: g.borderColor),
        ),
      ),
    );
  }
}

class SeverityBadge extends StatelessWidget {
  const SeverityBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final color = AppColors.severityColor(label, brightness);
    final icon = switch (label.toLowerCase()) {
      'high' => Icons.warning_rounded,
      'medium' => Icons.error_outline_rounded,
      _ => Icons.check_circle_outline_rounded,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
        ],
      ),
    );
  }
}

class StatusTimeline extends StatelessWidget {
  const StatusTimeline({super.key, required this.currentStatus});

  final String currentStatus;
  static const steps = ['Submitted', 'Analyzed', 'Assigned', 'Resolved'];

  @override
  Widget build(BuildContext context) {
    if (currentStatus.toLowerCase() == 'rejected') {
      final err = Theme.of(context).colorScheme.error;
      return Row(
        children: [
          Icon(Icons.cancel_outlined, color: err, size: 18),
          const SizedBox(width: 6),
          Text('Rejected (failed verification)', style: TextStyle(color: err, fontWeight: FontWeight.w700, fontSize: 12)),
        ],
      );
    }
    final idx = steps.indexWhere((s) => s.toLowerCase() == currentStatus.toLowerCase());
    final activeIdx = idx < 0 ? 0 : idx;
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      children: List.generate(steps.length, (i) {
        final done = i <= activeIdx;
        return Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 3,
                      color: i == 0 ? Colors.transparent : (done ? primary : Colors.grey.shade500),
                    ),
                  ),
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: done ? primary : Colors.grey.shade600,
                    child: Icon(done ? Icons.check : Icons.circle, size: 12, color: Colors.white),
                  ),
                  Expanded(
                    child: Container(
                      height: 3,
                      color: i == steps.length - 1
                          ? Colors.transparent
                          : (i < activeIdx ? primary : Colors.grey.shade500),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                steps[i],
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: done ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, this.message = 'Live server offline — showing cached data.'});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFF92400E), // WCAG AA >= 7:1 with white text
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

enum ViewStateKind { loading, empty, error, offline, permissionDenied }

class StateView extends StatelessWidget {
  const StateView({
    super.key,
    required this.kind,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final ViewStateKind kind;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    if (kind == ViewStateKind.loading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle!, textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      );
    }

    final icon = switch (kind) {
      ViewStateKind.empty => Icons.inbox_outlined,
      ViewStateKind.error => Icons.error_outline_rounded,
      ViewStateKind.offline => Icons.wifi_off_rounded,
      ViewStateKind.permissionDenied => Icons.lock_outline_rounded,
      ViewStateKind.loading => Icons.hourglass_empty_rounded,
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
              if (subtitle != null) ...[
                const SizedBox(height: 8),
                Text(subtitle!, textAlign: TextAlign.center),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                SoftButton(label: actionLabel!, onPressed: onAction),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

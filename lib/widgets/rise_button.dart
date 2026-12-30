import 'package:flutter/cupertino.dart';

import '../theme/app_theme.dart';

/// Rise's button, following the HIG's three weights.
///
///   [RiseButton.primary]   filled amber, the one thing to do
///   [RiseButton.secondary] tinted gray fill, a real alternative
///   [RiseButton.ghost]     plain tinted text, an escape hatch
///
/// Press feedback is a short scale/opacity change — no ripple. The animation
/// collapses to zero when the OS reduce-motion setting is on.
class RiseButton extends StatefulWidget {
  const RiseButton._({
    super.key,
    required this.label,
    required this.weight,
    this.icon,
    this.onPressed,
    this.expand = false,
  });

  /// The one thing to do on the screen.
  factory RiseButton.primary({
    Key? key,
    required String label,
    IconData? icon,
    VoidCallback? onPressed,
    bool expand = false,
  }) =>
      RiseButton._(
        key: key,
        label: label,
        icon: icon,
        onPressed: onPressed,
        expand: expand,
        weight: _Weight.primary,
      );

  /// A real alternative, but not the main action.
  factory RiseButton.secondary({
    Key? key,
    required String label,
    IconData? icon,
    VoidCallback? onPressed,
    bool expand = false,
  }) =>
      RiseButton._(
        key: key,
        label: label,
        icon: icon,
        onPressed: onPressed,
        expand: expand,
        weight: _Weight.secondary,
      );

  /// An escape hatch: cancel, skip, back.
  factory RiseButton.ghost({
    Key? key,
    required String label,
    IconData? icon,
    VoidCallback? onPressed,
    bool expand = false,
  }) =>
      RiseButton._(
        key: key,
        label: label,
        icon: icon,
        onPressed: onPressed,
        expand: expand,
        weight: _Weight.ghost,
      );

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool expand;
  final _Weight weight;

  @override
  State<RiseButton> createState() => _RiseButtonState();
}

enum _Weight { primary, secondary, ghost }

class _RiseButtonState extends State<RiseButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final pressed = _pressed && enabled;

    // Press feedback: a small scale, 100ms (micro tier). Instant with
    // reduce-motion on.
    final scale = pressed ? 0.97 : 1.0;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: scale,
          duration: AppMotion.adapt(context, AppMotion.micro),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: AppMotion.adapt(context, AppMotion.micro),
            curve: Curves.easeOut,
            height: widget.weight == _Weight.ghost ? 44 : 52,
            padding: EdgeInsets.symmetric(
              horizontal: widget.weight == _Weight.ghost ? 14 : 22,
            ),
            decoration: _decoration(enabled, pressed),
            child: Row(
              mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 19, color: _foreground(enabled)),
                  const SizedBox(width: 8),
                ],
                Text(
                  widget.label,
                  style: AppType.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: _foreground(enabled),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _decoration(bool enabled, bool pressed) {
    final radius = BorderRadius.circular(AppColors.radiusButton);

    switch (widget.weight) {
      case _Weight.primary:
        return BoxDecoration(
          borderRadius: radius,
          color: !enabled
              ? AppColors.surfaceHigh
              : pressed
                  ? AppColors.primary.withValues(alpha: 0.82)
                  : AppColors.primary,
        );
      case _Weight.secondary:
        return BoxDecoration(
          borderRadius: radius,
          color: !enabled
              ? AppColors.surfaceHigh.withValues(alpha: 0.5)
              : pressed
                  ? AppColors.surfaceHighest
                  : AppColors.surfaceHigh,
        );
      case _Weight.ghost:
        return BoxDecoration(
          borderRadius: radius,
          color: pressed
              ? AppColors.onSurfaceGhost
              : CupertinoColors.transparent,
        );
    }
  }

  Color _foreground(bool enabled) {
    if (!enabled) return AppColors.onSurfaceGhost;
    switch (widget.weight) {
      case _Weight.primary:
        return AppColors.onPrimary;
      case _Weight.secondary:
        return AppColors.onSurface;
      case _Weight.ghost:
        return AppColors.primary;
    }
  }
}

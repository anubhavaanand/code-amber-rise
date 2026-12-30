import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// HIG-native building blocks used across Rise's screens.
///
/// These wrap Flutter's Cupertino widgets with Rise's palette and type ramp:
/// inset grouped surfaces, 44pt+ rows, switches, segmented controls, alerts,
/// action sheets, modal sheets and a transient HUD. Nothing here draws a
/// Material ripple.

/// A Cupertino navigation bar styled for Rise.
class RiseNavBar extends StatelessWidget implements ObstructingPreferredSizeWidget {
  const RiseNavBar({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
    this.automaticallyImplyLeading = true,
    this.previousPageTitle,
  });

  final String title;
  final Widget? leading;
  final Widget? trailing;
  final bool automaticallyImplyLeading;
  final String? previousPageTitle;

  @override
  Size get preferredSize => const Size.fromHeight(44);

  @override
  bool shouldFullyObstruct(BuildContext context) => true;

  @override
  Widget build(BuildContext context) {
    return CupertinoNavigationBar(
      leading: leading,
      automaticallyImplyLeading: automaticallyImplyLeading,
      previousPageTitle: previousPageTitle,
      middle: Text(title, style: AppType.headline),
      trailing: trailing,
      backgroundColor: AppColors.background.withValues(alpha: 0.86),
      brightness: Brightness.dark,
      enableBackgroundFilterBlur: true,
      automaticBackgroundVisibility: true,
      border: const Border(
        bottom: BorderSide(color: AppColors.outline, width: AppColors.hairline),
      ),
    );
  }
}

/// A Cupertino nav-bar action with a 48dp target and no ripple.
class RiseNavAction extends StatelessWidget {
  const RiseNavAction({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
    this.size = 24,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final button = CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: const Size(AppSizes.minTouchTarget, AppSizes.minTouchTarget),
      pressedOpacity: 0.5,
      onPressed: onPressed,
      child: Icon(
        icon,
        size: size,
        color: onPressed == null
            ? AppColors.onSurfaceGhost
            : (color ?? AppColors.primary),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// A plain glyph action (back, close, stepper) with a 48dp hit area.
class RiseIconButton extends StatelessWidget {
  const RiseIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.color,
    this.size = 24,
    this.tooltip,
    this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;
  final String? tooltip;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final button = CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: const Size(AppSizes.minTouchTarget, AppSizes.minTouchTarget),
      pressedOpacity: 0.5,
      onPressed: onPressed,
      child: Icon(
        icon,
        size: size,
        color: enabled
            ? (color ?? AppColors.primary)
            : AppColors.onSurfaceGhost,
      ),
    );
    Widget result = semanticLabel == null
        ? button
        : Semantics(button: true, label: semanticLabel, child: button);
    if (tooltip != null) {
      result = Tooltip(message: tooltip!, child: result);
    }
    return result;
  }
}

/// The inset grouped surface every screen uses for content.
class RiseCard extends StatelessWidget {
  const RiseCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
    this.color = AppColors.surface,
    this.radius = AppColors.radiusCard,
    this.border = true,
    this.clip = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color color;
  final double? radius;
  final bool border;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    Widget content = Padding(padding: padding, child: child);
    if (clip) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(radius ?? AppColors.radiusCard),
        child: content,
      );
    }
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius ?? AppColors.radiusCard),
        border: border
            ? Border.all(color: AppColors.outline, width: AppColors.hairline)
            : null,
      ),
      child: content,
    );
  }
}

/// A grouped list: rows separated by inset hairlines inside one surface.
class RiseGroupedList extends StatelessWidget {
  const RiseGroupedList({
    super.key,
    required this.children,
    this.separatorIndent = 16,
    this.margin = EdgeInsets.zero,
  });

  final List<Widget> children;
  final double separatorIndent;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return RiseCard(
      margin: margin,
      clip: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Padding(
                padding: EdgeInsets.only(left: separatorIndent),
                child: const SizedBox(
                  height: AppColors.hairline,
                  child: ColoredBox(color: AppColors.outline),
                ),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One row inside a grouped list, with a 48dp minimum target and press fade.
class RiseRow extends StatelessWidget {
  const RiseRow({
    super.key,
    required this.title,
    this.leading,
    this.icon,
    this.iconColor,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.showChevron = true,
    this.destructive = false,
    this.titleColor,
    this.minHeight = AppSizes.rowHeight,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
  });

  final String title;
  final Widget? leading;
  final IconData? icon;
  final Color? iconColor;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;
  final bool destructive;
  final Color? titleColor;
  final double minHeight;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final fg = destructive ? AppColors.error : (titleColor ?? AppColors.onSurface);

    Widget? leadingWidget = leading;
    if (leadingWidget == null && icon != null) {
      leadingWidget = Icon(
        icon,
        size: 22,
        color: iconColor ?? (destructive ? AppColors.error : AppColors.onSurfaceVariant),
      );
    }

    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            if (leadingWidget != null) ...[
              leadingWidget,
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppType.body.copyWith(
                      color: fg,
                      height: 1.25,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: AppType.footnote.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 12),
              Text(
                value!,
                style: AppType.subhead.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
            if (trailing != null) ...[
              const SizedBox(width: 10),
              trailing!,
            ],
            if (onTap != null && showChevron && trailing == null) ...[
              const SizedBox(width: 6),
              const Icon(
                CupertinoIcons.chevron_forward,
                size: 17,
                color: AppColors.onSurfaceFaint,
              ),
            ],
          ],
        ),
      ),
    );

    if (onTap == null) return content;

    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size(double.infinity, minHeight),
      pressedOpacity: 0.55,
      onPressed: onTap,
      child: content,
    );
  }
}

/// HIG-style switch in Rise's palette.
class RiseSwitch extends StatelessWidget {
  const RiseSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return CupertinoSwitch(
      value: value,
      onChanged: onChanged,
      activeTrackColor: AppColors.primary,
      inactiveTrackColor: AppColors.surfaceHighest,
      thumbColor: CupertinoColors.white,
      inactiveThumbColor: CupertinoColors.white,
    );
  }
}

/// HIG segmented control with amber selection and equal-width segments.
class RiseSegmented<T extends Object> extends StatelessWidget {
  const RiseSegmented({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
  });

  final Map<T, String> items;
  final T value;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = items.length;
        final available = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 96.0 * count;
        final segmentWidth = (available - 8) / count;
        final children = <T, Widget>{
          for (final entry in items.entries)
            entry.key: SizedBox(
              width: segmentWidth,
              height: 34,
              child: Center(
                child: Text(
                  entry.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.subhead.copyWith(
                    fontWeight: FontWeight.w600,
                    color: entry.key == value
                        ? AppColors.onPrimary
                        : AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        };

        return CupertinoSlidingSegmentedControl<T>(
          groupValue: value,
          onValueChanged: (selected) {
            if (selected != null) onChanged?.call(selected);
          },
          thumbColor: AppColors.primary,
          backgroundColor: AppColors.surfaceHigh,
          padding: const EdgeInsets.all(2),
          children: children,
        );
      },
    );
  }
}

/// Uppercase grouped-section heading (HIG group header).
class RiseSectionHeader extends StatelessWidget {
  const RiseSectionHeader(
    this.title, {
    super.key,
    this.top = 24,
    this.bottom = 8,
    this.trailing,
  });

  final String title;
  final double top;
  final double bottom;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(4, top, 4, bottom),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: AppType.footnoteSemibold.copyWith(
                color: AppColors.onSurfaceVariant,
                letterSpacing: 0.3,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Small centered iOS-style activity indicator.
class RiseLoading extends StatelessWidget {
  const RiseLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CupertinoActivityIndicator(
        radius: 14,
        color: AppColors.onSurfaceVariant,
      ),
    );
  }
}

/// Optional refreshable sliver list used by pull-to-refresh tabs.
class RiseRefreshView extends StatelessWidget {
  const RiseRefreshView({
    super.key,
    required this.onRefresh,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 104),
  });

  final Future<void> Function() onRefresh;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        CupertinoSliverRefreshControl(onRefresh: onRefresh),
        SliverPadding(
          padding: padding,
          sliver: SliverList(
            delegate: SliverChildListDelegate(children),
          ),
        ),
      ],
    );
  }
}

/// Empty-state block for lists and cards.
class RiseEmptyState extends StatelessWidget {
  const RiseEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
    this.padding = const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: AppColors.onSurfaceGhost),
          const SizedBox(height: 14),
          Text(title, style: AppType.title3, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: AppType.subhead.copyWith(color: AppColors.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          if (action != null) ...[
            const SizedBox(height: 20),
            action!,
          ],
        ],
      ),
    );
  }
}

// ── Alerts & sheets ─────────────────────────────────────────────────────────

/// A HIG alert title/content pair with Cupertino dialog actions.
Future<T?> showRiseAlert<T>({
  required BuildContext context,
  required String title,
  required String message,
  required List<Widget> actions,
}) {
  return showCupertinoDialog<T>(
    context: context,
    barrierDismissible: true,
    builder: (context) => CupertinoAlertDialog(
      title: Text(title, style: AppType.headline),
      content: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(message, style: AppType.subhead),
      ),
      actions: actions,
    ),
  );
}

/// Standard alert action.
Widget riseAlertAction(
  String label,
  VoidCallback onPressed, {
  bool isDefault = false,
  bool isDestructive = false,
}) {
  return CupertinoDialogAction(
    isDefaultAction: isDefault,
    isDestructiveAction: isDestructive,
    onPressed: onPressed,
    child: Text(label),
  );
}

/// A HIG confirmation alert that resolves to true when confirmed.
Future<bool> showRiseConfirm({
  required BuildContext context,
  required String title,
  required String message,
  String cancelLabel = 'Cancel',
  String confirmLabel = 'OK',
  bool destructive = false,
}) async {
  final result = await showCupertinoDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (context) => CupertinoAlertDialog(
      title: Text(title, style: AppType.headline),
      content: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(message, style: AppType.subhead),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        CupertinoDialogAction(
          isDefaultAction: !destructive,
          isDestructiveAction: destructive,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// The rounded sheet chrome: grabber, optional title, dark grouped surface.
class RiseSheet extends StatelessWidget {
  const RiseSheet({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 16),
    this.maxHeightFactor = 0.82,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppColors.radiusSheet),
          ),
          border: Border(
            top: BorderSide(color: AppColors.outline, width: AppColors.hairline),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              const RiseGrabber(),
              if (title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 12, 10),
                  child: Row(
                    children: [
                      Expanded(child: Text(title!, style: AppType.title3)),
                      if (trailing != null) trailing!,
                    ],
                  ),
                )
              else
                const SizedBox(height: 8),
              Flexible(child: Padding(padding: padding, child: child)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The little drag handle at the top of a modal sheet.
class RiseGrabber extends StatelessWidget {
  const RiseGrabber({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 5,
      decoration: BoxDecoration(
        color: AppColors.onSurfaceGhost,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}

/// Presents [child] in a HIG modal sheet.
Future<T?> showRiseSheet<T>({
  required BuildContext context,
  required Widget child,
}) {
  return showCupertinoModalPopup<T>(
    context: context,
    barrierColor: const Color(0x99000000),
    builder: (context) => child,
  );
}

/// Presents a scrollable, draggable HIG sheet.
Future<T?> showRiseDraggableSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext context, ScrollController controller)
      builder,
  double initialSize = 0.72,
  double minSize = 0.45,
  double maxSize = 0.92,
}) {
  return showCupertinoModalPopup<T>(
    context: context,
    barrierColor: const Color(0x99000000),
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: initialSize,
      minChildSize: minSize,
      maxChildSize: maxSize,
      expand: false,
      builder: (context, controller) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppColors.radiusSheet),
            ),
            border: Border(
              top: BorderSide(color: AppColors.outline, width: AppColors.hairline),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 8),
                const RiseGrabber(),
                const SizedBox(height: 8),
                Expanded(child: builder(context, controller)),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// A single choice offered by [showRiseChoiceSheet].
class RiseChoice<T extends Object> {
  const RiseChoice({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
    this.leading,
  });

  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
  final Widget? leading;
}

/// A sheet listing choices with a check mark on the selected one.
Future<T?> showRiseChoiceSheet<T extends Object>({
  required BuildContext context,
  required String title,
  required List<RiseChoice<T>> choices,
  T? selected,
  String? message,
}) {
  return showRiseSheet<T>(
    context: context,
    child: RiseSheet(
      title: title,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text(
                  message,
                  style: AppType.footnote
                      .copyWith(color: AppColors.onSurfaceVariant),
                ),
              ),
            ],
            RiseGroupedList(
              children: [
                for (final choice in choices)
                  RiseRow(
                    leading: choice.leading,
                    icon: choice.icon,
                    title: choice.label,
                    subtitle: choice.subtitle,
                    showChevron: false,
                    trailing: choice.value == selected
                        ? const Icon(
                            CupertinoIcons.check_mark,
                            size: 20,
                            color: AppColors.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(choice.value),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// HIG-styled search field for settings and lists.
class RiseSearchField extends StatelessWidget {
  const RiseSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.placeholder = 'Search',
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    return CupertinoSearchTextField(
      controller: controller,
      onChanged: onChanged,
      placeholder: placeholder,
      style: AppType.body,
      placeholderStyle: AppType.body.copyWith(color: AppColors.onSurfaceFaint),
      backgroundColor: AppColors.surface,
      borderRadius: BorderRadius.circular(10),
      itemColor: AppColors.onSurfaceVariant,
      cursorColor: AppColors.primary,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
    );
  }
}

/// A transient HUD-style confirmation (HIG has no snack bar).
///
/// It fades in above the tab bar and removes itself after [duration].
void showRiseToast(
  BuildContext context,
  String message, {
  IconData icon = CupertinoIcons.checkmark_circle_fill,
  Color color = AppColors.success,
  Duration duration = const Duration(seconds: 2),
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => Positioned(
      left: 24,
      right: 24,
      bottom: bottomInset + 96,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: AppColors.surfaceHighest.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: AppColors.outline,
                width: AppColors.hairline,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    message,
                    style: AppType.subhead.copyWith(color: AppColors.onSurface),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  Timer(duration, () {
    if (entry.mounted) entry.remove();
  });
}

/// Light haptic used for selection and confirmation feedback.
void riseHaptic() {
  HapticFeedback.selectionClick();
}

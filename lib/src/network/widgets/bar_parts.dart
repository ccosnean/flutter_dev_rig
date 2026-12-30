import 'package:flutter/material.dart';

/// The space a floating bar can cover at the bottom of a page.
double floatingBarSpace(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom +
    MediaQuery.textScalerOf(context).scale(70) +
    72;

/// The size of icon buttons in a bar.
const barIconConstraints = BoxConstraints.tightFor(width: 44, height: 44);

/// Places a bar at the bottom of a page and animates between its forms, which
/// need different keys.
class MorphingBar extends StatelessWidget {
  const MorphingBar({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      12,
      0,
      12,
      12 + MediaQuery.paddingOf(context).bottom,
    ),
    child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .3),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.bottomCenter,
        children: [
          // On its way out it must not catch taps meant for the new one.
          for (final child in previous) IgnorePointer(child: child),
          ?current,
        ],
      ),
      child: child,
    ),
  );
}

/// The background of a floating bar.
class BarSurface extends StatelessWidget {
  const BarSurface({required this.child, this.radius = 20, super.key});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Theme(
      // Compact density would shrink the targets again.
      data: theme.copyWith(visualDensity: VisualDensity.standard),
      child: Material(
        elevation: 6,
        shadowColor: Colors.black54,
        // Floating things are lighter than the page in both themes.
        color: scheme.brightness == Brightness.light
            ? scheme.surfaceContainerLowest
            : scheme.surfaceContainerHigh,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .6)),
        ),
        child: child,
      ),
    );
  }
}

/// An icon over its label. Buttons share the width of the bar, so none is
/// small or out of sight.
class BarAction extends StatelessWidget {
  const BarAction(
    this.icon,
    this.label, {
    required this.onTap,
    this.isMain = false,
    super.key,
  });

  final IconData icon;
  final String label;

  /// Null while it can't be used.
  final VoidCallback? onTap;
  final bool isMain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = onTap == null
        ? scheme.onSurface.withValues(alpha: .38)
        : isMain
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Material(
        color: isMain && onTap != null
            ? scheme.primaryContainer
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(icon, size: 20, color: color),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

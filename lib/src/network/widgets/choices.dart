import 'package:flutter/material.dart';

/// A titled row of [ChoiceButton]s, or of anything else.
class ChoiceSection extends StatelessWidget {
  const ChoiceSection(
    this.title,
    this.choices, {
    this.topPadding = 14,
    super.key,
  });

  final String title;
  final List<Widget> choices;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(top: topPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: choices),
        ],
      ),
    );
  }
}

/// An option that can be picked.
class ChoiceButton extends StatelessWidget {
  const ChoiceButton(
    this.label, {
    required this.selected,
    required this.onTap,
    this.count,
    this.padding = 14,
    super.key,
  });

  final String label;

  /// How many requests have this value.
  final int? count;
  final bool selected;

  /// Left and right of the label.
  final double padding;

  /// Null while it can't be picked.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected
        ? scheme.onPrimaryContainer
        : count == 0 || onTap == null
        ? scheme.onSurfaceVariant.withValues(alpha: .7)
        : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 52),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: padding, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(color: color),
                    ),
                  ),
                  if (count case final count? when count > 0) ...[
                    const SizedBox(width: 6),
                    Text(
                      '$count',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: color.withValues(alpha: .65),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

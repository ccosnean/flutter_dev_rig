import 'package:flutter/material.dart';

import '../analysis/analysis.dart';
import 'traffic_controller.dart';
import 'traffic_labels.dart';

/// Shows the filters over the list, which updates as they change.
Future<void> showFilterSheet(BuildContext context, TrafficController traffic) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      showDragHandle: true,
      // Light enough to see the list react.
      barrierColor: Colors.black26,
      builder: (context) => ListenableBuilder(
        listenable: traffic,
        builder: (context, _) => _FilterSheet(traffic),
      ),
    );

class _FilterSheet extends StatelessWidget {
  const _FilterSheet(this.traffic);

  final TrafficController traffic;

  static const _durations = [
    Duration(milliseconds: 100),
    Duration(milliseconds: 250),
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statuses = <StatusFilter, int>{};
    // Picked values stay on offer when their last request is gone.
    final methods = {for (final method in traffic.methods) method: 0};
    final hosts = {for (final host in traffic.hosts) host: 0};
    for (final record in traffic.records) {
      if (StatusFilter.of(record) case final status?) {
        statuses[status] = (statuses[status] ?? 0) + 1;
      }
      final request = record.request;
      methods[request.method] = (methods[request.method] ?? 0) + 1;
      hosts[request.uri.host] = (hosts[request.uri.host] ?? 0) + 1;
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Filter',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${traffic.visible.length} of '
                      '${traffic.records.length} requests',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: traffic.isFiltering ? traffic.resetFilters : null,
                child: const Text('Reset'),
              ),
            ],
          ),
          _Section('Status', [
            for (final status in StatusFilter.values)
              _Choice(
                statusFilterLabel(status),
                count: statuses[status] ?? 0,
                selected: traffic.statuses.contains(status),
                onTap: () => traffic.toggleFilter(traffic.statuses, status),
              ),
          ]),
          // With a single value there is nothing to choose.
          if (methods.length > 1)
            _Section('Method', [
              for (final method in methods.keys.toList()..sort())
                _Choice(
                  method,
                  count: methods[method]!,
                  selected: traffic.methods.contains(method),
                  onTap: () => traffic.toggleFilter(traffic.methods, method),
                ),
            ]),
          if (hosts.length > 1)
            _Section('Host', [
              for (final host in hosts.keys.toList()..sort())
                _Choice(
                  host,
                  count: hosts[host]!,
                  selected: traffic.hosts.contains(host),
                  onTap: () => traffic.toggleFilter(traffic.hosts, host),
                ),
            ]),
          _Section('Took at least', [
            for (final duration in _durations)
              _Choice(
                durationLabel(duration),
                selected: traffic.slowerThan == duration,
                onTap: () => traffic.updateFilters(
                  () => traffic.slowerThan = traffic.slowerThan == duration
                      ? null
                      : duration,
                ),
              ),
          ]),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.choices);

  final String title;
  final List<Widget> choices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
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

class _Choice extends StatelessWidget {
  const _Choice(
    this.label, {
    required this.selected,
    required this.onTap,
    this.count,
  });

  final String label;

  /// How many requests have this value.
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected
        ? scheme.onPrimaryContainer
        : count == 0
        ? scheme.onSurfaceVariant.withValues(alpha: .7)
        : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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

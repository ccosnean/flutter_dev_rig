import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import '../widgets/bar_parts.dart';
import '../widgets/collapsing_pages.dart';
import '../widgets/title_bar.dart';
import 'traffic_bar.dart';
import 'traffic_controller.dart';
import 'traffic_labels.dart';
import 'traffic_rows.dart';

/// The traffic list. Its title stays at the top and the rest scrolls.
class TrafficPage extends StatefulWidget {
  const TrafficPage({
    required this.traffic,
    required this.scroll,
    required this.onOpen,
    this.actions = const [],
    super.key,
  });

  final TrafficController traffic;
  final ScrollController scroll;
  final void Function(CapturedOperation record) onOpen;

  /// Buttons next to the title.
  final List<Widget> actions;

  @override
  State<TrafficPage> createState() => _TrafficPageState();
}

class _TrafficPageState extends State<TrafficPage> {
  final _listKey = GlobalKey();
  late TrafficRowMetrics _metrics;
  late var _items = _traffic.items;
  late var _filterVersion = _traffic.filterVersion;

  TrafficController get _traffic => widget.traffic;
  ScrollController get _scroll => widget.scroll;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void didUpdateWidget(TrafficPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.traffic == widget.traffic) return;
    oldWidget.traffic.removeListener(_onTraffic);
    _items = _traffic.items;
    _filterVersion = _traffic.filterVersion;
    _connect();
  }

  void _connect() {
    _traffic
      ..addListener(_onTraffic)
      ..onReveal = _scrollToItem;
  }

  @override
  void dispose() {
    _traffic.removeListener(_onTraffic);
    super.dispose();
  }

  void _onTraffic() {
    final items = _traffic.items;
    if (_filterVersion != _traffic.filterVersion) {
      _filterVersion = _traffic.filterVersion;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } else if (!identical(items, _items)) {
      _keepPlace(items);
    }
    setState(() => _items = items);
  }

  /// Where the rows start in the scroll view, and the part of them that is
  /// under the title.
  (double start, double hidden)? get _rowsPosition {
    final rows = _listKey.currentContext?.findRenderObject() as RenderSliver?;
    if (rows == null || !_scroll.hasClients) return null;
    final start = rows.constraints.precedingScrollExtent;
    return (start, _scroll.offset + titleBarHeight(context) - start);
  }

  /// Keeps the request at the top where it is when requests arrive above it,
  /// or when the view changes.
  void _keepPlace(List<TrafficItem> items) {
    final position = _rowsPosition;
    if (position == null || position.$2 <= 0) return;
    var offset = 0.0;
    double? before;
    String? id;
    for (final item in _items) {
      final end = offset + _metrics.extentOf(item);
      if (end > position.$2 && item is RequestItem) {
        before = offset;
        id = item.record.id;
        break;
      }
      offset = end;
    }
    if (before == null) return;
    offset = 0;
    for (final item in items) {
      if (item is RequestItem && item.record.id == id) {
        _scroll.position.correctBy(offset - before);
        return;
      }
      offset += _metrics.extentOf(item);
    }
  }

  void _scrollToItem(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index >= _items.length) return;
      final rows = _rowsPosition;
      if (rows == null) return;
      final top =
          rows.$1 +
          _items.take(index).fold(0.0, (sum, i) => sum + _metrics.extentOf(i));
      final bottom = top + _metrics.extentOf(_items[index]);
      final position = _scroll.position;
      final highest = top - titleBarHeight(context);
      final lowest =
          bottom - position.viewportDimension + floatingBarSpace(context);
      final target = position.pixels > highest
          ? highest
          : math.max(position.pixels, math.min(lowest, highest));
      if (target == position.pixels) return;
      unawaited(
        position.animateTo(
          target.clamp(position.minScrollExtent, position.maxScrollExtent),
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  bool _onScroll(UserScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical &&
        notification.direction != ScrollDirection.idle &&
        _traffic.barMode == TrafficBarMode.view) {
      _traffic.barMode = TrafficBarMode.idle;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _metrics = TrafficRowMetrics(
        context,
        width: constraints.maxWidth,
        methodLength: _traffic.methodLength,
      );
      return _buildPage(context);
    },
  );

  Widget _buildPage(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: NotificationListener<UserScrollNotification>(
          onNotification: _onScroll,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: Scrollbar(
              controller: _scroll,
              interactive: true,
              child: CustomScrollView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  PinnedHeaderSliver(
                    child: PinnedTitleBar(
                      'Network activity',
                      scroll: _scroll,
                      actions: widget.actions,
                    ),
                  ),
                  SliverToBoxAdapter(child: _Summary(_traffic)),
                  if (_traffic.isFiltering)
                    SliverToBoxAdapter(child: _FilterTags(_traffic)),
                  if (_items.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _Empty(_traffic),
                    )
                  else ...[
                    SliverVariedExtentList.builder(
                      key: _listKey,
                      itemCount: _items.length,
                      itemExtentBuilder: (index, _) => index < _items.length
                          ? _metrics.extentOf(_items[index])
                          : null,
                      itemBuilder: (context, index) => _buildRow(_items[index]),
                    ),
                    SliverToBoxAdapter(child: _Footnote(_traffic)),
                    SliverPageEnd(minimum: floatingBarSpace(context)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      Positioned(left: 0, right: 0, bottom: 0, child: TrafficBar(_traffic)),
    ],
  );

  Widget _buildRow(TrafficItem item) => switch (item) {
    RequestItem(:final record) => RequestRow(
      key: ValueKey(record.id),
      item: item,
      metrics: _metrics,
      selected: record.id == _traffic.selected,
      onTap: () {
        // The search field closes itself when it loses focus.
        if (_traffic.barMode == TrafficBarMode.search) {
          FocusScope.of(context).unfocus();
        }
        _traffic.barMode = TrafficBarMode.idle;
        widget.onOpen(record);
      },
    ),
    EndpointItem(:final group) => EndpointRow(
      key: ValueKey(group.key),
      item: item,
      metrics: _metrics,
      onTap: () => _traffic.toggleGroup(group.key),
    ),
    PathItem(:final key) => PathRow(
      key: ValueKey(key),
      item: item,
      metrics: _metrics,
      onTap: () => _traffic.toggleGroup(key),
    ),
  };
}

class _Summary extends StatelessWidget {
  const _Summary(this.traffic);

  final TrafficController traffic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final records = traffic.records;
    final failures = records.where(isFailure).length;
    final pending = records
        .where((record) => record.status == TrafficStatus.pending)
        .length;
    final session = traffic.session;
    final style = theme.textTheme.bodySmall!.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                session.captureEnabled ? Icons.circle : Icons.pause,
                size: session.captureEnabled ? 8 : 12,
                color: session.captureEnabled ? scheme.error : scheme.tertiary,
              ),
              const SizedBox(width: 6),
              Text(
                session.isClosed
                    ? 'Closed'
                    : session.captureEnabled
                    ? 'Recording'
                    : 'Paused',
                style: style,
              ),
            ],
          ),
          Text(
            traffic.isFiltering && records.isNotEmpty
                ? '${traffic.visible.length} of ${records.length} requests'
                : records.length == 1
                ? '1 request'
                : '${records.length} requests',
            style: style,
          ),
          if (failures > 0)
            Text(
              '$failures failed',
              style: style.copyWith(color: scheme.error),
            ),
          if (pending > 0)
            Text(
              '$pending pending',
              style: style.copyWith(color: scheme.tertiary),
            ),
        ],
      ),
    );
  }
}

/// What narrows the list. Tapping a tag removes it.
class _FilterTags extends StatelessWidget {
  const _FilterTags(this.traffic);

  final TrafficController traffic;

  @override
  Widget build(BuildContext context) {
    final tags = [
      if (traffic.search.isNotEmpty)
        (
          '“${traffic.search}”${traffic.searchBodies ? ' in bodies' : ''}',
          () => traffic.updateFilters(() => traffic.search = ''),
        ),
      for (final status in traffic.statuses)
        (
          statusFilterLabel(status),
          () => traffic.toggleFilter(traffic.statuses, status),
        ),
      for (final method in traffic.methods)
        (method, () => traffic.toggleFilter(traffic.methods, method)),
      for (final host in traffic.hosts)
        (host, () => traffic.toggleFilter(traffic.hosts, host)),
      if (traffic.slowerThan case final duration?)
        (
          '≥ ${durationLabel(duration)}',
          () => traffic.updateFilters(() => traffic.slowerThan = null),
        ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        spacing: 8,
        children: [
          for (final (label, remove) in tags) _Tag(label, onRemove: remove),
          if (tags.length > 1)
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 40)),
              onPressed: traffic.resetFilters,
              child: const Text('Reset filters'),
            ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, {required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Tooltip(
      message: 'Remove filter $label',
      child: Material(
        color: scheme.primaryContainer.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onRemove,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.only(left: 12, right: 8),
              child: Row(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.close, size: 16, color: scheme.onPrimaryContainer),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Footnote extends StatelessWidget {
  const _Footnote(this.traffic);

  final TrafficController traffic;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Text(
      '${(traffic.session.retainedBytes / 1048576).toStringAsFixed(1)} MiB '
      'retained',
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: Theme.of(context).colorScheme.outline),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.traffic);

  final TrafficController traffic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isFiltered = traffic.records.isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(32, 24, 32, floatingBarSpace(context)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isFiltered ? Icons.search_off : Icons.wifi_tethering,
            size: 36,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(height: 14),
          Text(
            isFiltered
                ? 'No matching requests'
                : traffic.session.captureEnabled
                ? 'Waiting for traffic'
                : 'Capture is paused',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          if (isFiltered)
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: traffic.resetFilters,
              child: const Text('Reset filters'),
            )
          else ...[
            Text(
              'Attach the interceptor to your Dio instance, then make a request.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            const SelectableText(
              'dio.interceptors.add(\n'
              '  DevRigDioInterceptor(session: session),\n'
              ');',
              style: inspectorMono,
            ),
          ],
        ],
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/inspector_style.dart';
import 'traffic_controller.dart';
import 'traffic_labels.dart';

const _gutter = 16.0;
const _chevronWidth = 20.0;

/// Row sizes for the current text size and width. Fixed heights let the list
/// keep its place when requests arrive above it.
class TrafficRowMetrics {
  TrafficRowMetrics(
    BuildContext context, {
    required this.width,
    required int methodLength,
  }) {
    final scaler = MediaQuery.textScalerOf(context);
    final large = scaler.scale(13) * 1.4;
    final small = scaler.scale(11) * 1.4;
    isStacked = width / scaler.scale(1) < 290;
    _request = (isStacked ? large + 2 : 0) + large + small + 21;
    _call = isStacked ? large + small + 21 : math.max(40, large + 18);
    _path = math.max(44, large + 20);
    final painter = TextPainter(
      text: TextSpan(text: '0000000000', style: _small),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    _character = painter.width / 10;
    painter.dispose();
    methodWidth = _character * methodLength + 1;
  }

  final double width;

  /// Large text and narrow lists put less on a line.
  late final bool isStacked;
  late final double _request;
  late final double _call;
  late final double _path;
  late final double _character;

  /// Fits the longest method, so that paths line up.
  late final double methodWidth;

  double extentOf(TrafficItem item) => switch (item) {
    RequestItem(detail: _?) => _call,
    RequestItem() || EndpointItem() => _request,
    PathItem() => _path,
  };

  /// What fits on the line of a request in a group. The status comes first.
  ({double status, bool duration, bool time}) fit(
    RequestItem item, {
    required String status,
    required String duration,
  }) {
    double sizeOf(int characters) => characters * _character + _gap;
    final line =
        width -
        _gutter * 2 -
        indentOf(item) -
        (item.showsMethod ? methodWidth + _gap : 0);
    // The status is 12 px, not 11.
    final beforeDuration = line - sizeOf(status.length) * 12 / 11;
    final beforeTime = beforeDuration - sizeOf(duration.length);
    return (
      status: math.max(0, line - _gap),
      duration: beforeDuration >= sizeOf(duration.length),
      time:
          (isStacked ? beforeDuration : beforeTime) >=
          sizeOf('00:00:00'.length),
    );
  }

  /// A step is the width of the arrow, so rows line up with their heading.
  double indentOf(TrafficItem item) =>
      math.min(item.depth, isStacked ? 2 : 4) * _chevronWidth;
}

const _gap = 10.0;
final _small = inspectorMono.copyWith(fontSize: 11, height: 1.4);

TextStyle _primary(ColorScheme scheme) =>
    inspectorMono.copyWith(fontSize: 13, height: 1.4, color: scheme.onSurface);

TextStyle _secondary(ColorScheme scheme) =>
    _small.copyWith(color: scheme.onSurfaceVariant);

class RequestRow extends StatelessWidget {
  const RequestRow({
    required this.item,
    required this.metrics,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final RequestItem item;
  final TrafficRowMetrics metrics;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final record = item.record;
    final uri = record.request.uri;
    final secondary = _secondary(scheme);
    Text text(String value, [TextStyle? style]) => Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style ?? secondary,
    );
    final method = text(
      record.request.method,
      secondary.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
    );
    final status = text(
      statusLabel(record),
      secondary.copyWith(
        fontSize: 12,
        color: statusColor(context, record),
        fontWeight: FontWeight.w700,
      ),
    );
    final duration = record.elapsed == null ? '' : elapsedLabel(record.elapsed);
    final time = record.startedAtUtc.toLocal().toIso8601String().substring(
      11,
      19,
    );
    final path = MiddleEllipsis(
      uri.path.isEmpty ? '/' : uri.path,
      tooltip: uri.toString(),
      style: _primary(scheme),
    );
    const gap = SizedBox(width: _gap);
    final fit = metrics.fit(
      item,
      status: statusLabel(record),
      duration: duration,
    );
    final lines = switch (item.detail) {
      final detail? => [
        Row(
          children: [
            if (item.showsMethod) ...[
              SizedBox(width: metrics.methodWidth, child: method),
              gap,
            ],
            if (fit.time) ...[text(time), gap],
            Expanded(
              child: metrics.isStacked
                  ? const SizedBox()
                  : MiddleEllipsis(
                      detail,
                      tooltip: uri.toString(),
                      style: secondary.copyWith(color: scheme.onSurface),
                    ),
            ),
            if (fit.duration && !metrics.isStacked) ...[gap, text(duration)],
            gap,
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: fit.status),
              child: status,
            ),
          ],
        ),
        if (metrics.isStacked)
          Row(
            children: [
              Expanded(child: MiddleEllipsis(detail, style: secondary)),
              gap,
              text(duration),
            ],
          ),
      ],
      null when metrics.isStacked => [
        Row(
          children: [
            Expanded(child: method),
            gap,
            status,
          ],
        ),
        path,
        text('$duration  $time  ${uri.host}'.trim()),
      ],
      null => [
        Row(
          children: [
            SizedBox(width: metrics.methodWidth, child: method),
            gap,
            Expanded(child: path),
            gap,
            status,
          ],
        ),
        Row(
          children: [
            SizedBox(width: metrics.methodWidth),
            gap,
            Expanded(child: text(uri.host)),
            gap,
            text('$duration  $time'.trim()),
          ],
        ),
      ],
    };
    return Semantics(
      selected: selected,
      button: true,
      label: '${record.request.method} ${uri.path} ${statusLabel(record)}',
      child: Material(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: dark ? .45 : .6)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.only(
              left: _gutter + metrics.indentOf(item),
              right: _gutter,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: lines,
            ),
          ),
        ),
      ),
    );
  }
}

class EndpointRow extends StatelessWidget {
  const EndpointRow({
    required this.item,
    required this.metrics,
    required this.onTap,
    super.key,
  });

  final EndpointItem item;
  final TrafficRowMetrics metrics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final group = item.group;
    final failures = group.failureCount;
    return _GroupRow(
      indent: metrics.indentOf(item),
      isOpen: item.isOpen,
      count: group.records.length,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MiddleEllipsis(
            '${group.method} ${group.path}',
            style: _primary(scheme).copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                if (group.averageElapsed case final average?)
                  TextSpan(text: 'avg ${elapsedLabel(average)}  '),
                if (failures > 0)
                  TextSpan(
                    text: '$failures failed  ',
                    style: TextStyle(color: scheme.error),
                  ),
                TextSpan(text: Uri.parse(group.origin).authority),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _secondary(scheme),
          ),
        ],
      ),
    );
  }
}

class PathRow extends StatelessWidget {
  const PathRow({
    required this.item,
    required this.metrics,
    required this.onTap,
    super.key,
  });

  final PathItem item;
  final TrafficRowMetrics metrics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _GroupRow(
      indent: metrics.indentOf(item),
      isOpen: item.isOpen,
      count: item.count,
      onTap: onTap,
      child: Align(
        alignment: Alignment.centerLeft,
        child: MiddleEllipsis(
          item.label,
          style: _primary(scheme).copyWith(
            fontWeight: item.depth == 0 ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.indent,
    required this.isOpen,
    required this.count,
    required this.onTap,
    required this.child,
  });

  final double indent;
  final bool isOpen;
  final int count;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      expanded: isOpen,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.only(
              left: _gutter - 4 + indent,
              right: _gutter,
            ),
            child: Row(
              children: [
                AnimatedRotation(
                  turns: isOpen ? .25 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Icon(
                    Icons.chevron_right,
                    size: _chevronWidth,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(child: child),
                const SizedBox(width: 10),
                Text('$count', style: _secondary(scheme)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shortens text in the middle, keeping both ends of a path.
class MiddleEllipsis extends StatelessWidget {
  const MiddleEllipsis(
    this.text, {
    required this.style,
    this.tooltip,
    super.key,
  });

  final String text;
  final TextStyle style;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final child = LayoutBuilder(
      builder: (context, constraints) => Text(
        _shorten(context, constraints.maxWidth),
        style: style,
        semanticsLabel: text,
        textDirection: TextDirection.ltr,
        maxLines: 1,
        overflow: TextOverflow.clip,
        softWrap: false,
      ),
    );
    return switch (tooltip) {
      final message? => Tooltip(message: message, child: child),
      null => child,
    };
  }

  String _shorten(BuildContext context, double width) {
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    final style = DefaultTextStyle.of(context).style.merge(this.style);
    bool fits(String value) {
      painter
        ..text = TextSpan(text: value, style: style)
        ..layout();
      return painter.width <= width;
    }

    try {
      if (fits(text)) return text;
      final characters = text.runes.map(String.fromCharCode).toList();
      String keep(int count) {
        final end = (count + 1) ~/ 2;
        return '${characters.take(count - end).join()}…'
            '${characters.skip(characters.length - end).join()}';
      }

      var low = 0;
      var high = characters.length - 1;
      while (low < high) {
        final middle = (low + high + 1) ~/ 2;
        if (fits(keep(middle))) {
          low = middle;
        } else {
          high = middle - 1;
        }
      }
      return keep(low);
    } finally {
      painter.dispose();
    }
  }
}

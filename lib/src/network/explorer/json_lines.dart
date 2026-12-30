import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import 'json_controller.dart';

const _chevronWidth = 24.0;
const _rightPadding = 12.0;
const _verticalPadding = 5.0;

double _indent(JsonLine line) => 6 + math.min(line.node.depth, 10) * 14.0;

/// Where every line starts, computed once per width and content.
///
/// Flutter's variable-extent list adds up extents from the first row for each
/// visible row, on every frame. With thousands of lines that is most of the
/// work of scrolling.
class JsonLineLayout {
  JsonLineLayout({
    required this.lines,
    required this.width,
    required this.scaler,
    required this.wrap,
  }) {
    final style = inspectorMono;
    final lineHeight = scaler.scale(style.fontSize!) * style.height!;
    minHeight = math.max(30, lineHeight + _verticalPadding * 2);
    offsets = List.filled(lines.length + 1, 0);

    double measure(String text, double maxWidth) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: maxWidth);
      final result = maxWidth.isFinite ? painter.height : painter.width;
      painter.dispose();
      return result;
    }

    // Most lines are short ASCII. If they'd fit even in the widest letters,
    // they don't need measuring.
    final widest = [
      'W',
      'M',
      'm',
      '@',
      '%',
    ].map((letter) => measure(letter, double.infinity)).reduce(math.max);
    for (final (index, line) in lines.indexed) {
      var height = minHeight;
      if (wrap) {
        final text = line.text;
        final available = math.max(
          20.0,
          width - _indent(line) - _chevronWidth - _rightPadding,
        );
        if (text.length * widest > available || !_isAscii(text)) {
          height = math.max(
            height,
            measure(text, available) + _verticalPadding * 2,
          );
        }
      }
      offsets[index + 1] = offsets[index] + height;
    }
  }

  /// The lines of [layout] from [start] up to [end], which it measured.
  JsonLineLayout.part(JsonLineLayout layout, int start, int end)
    : lines = layout.lines.sublist(start, end),
      width = layout.width,
      scaler = layout.scaler,
      wrap = layout.wrap {
    minHeight = layout.minHeight;
    offsets = [
      for (var i = start; i <= end; i++)
        layout.offsets[i] - layout.offsets[start],
    ];
  }

  final List<JsonLine> lines;
  final double width;
  final TextScaler scaler;
  final bool wrap;
  late final double minHeight;
  late final List<double> offsets;

  static bool _isAscii(String text) =>
      !text.codeUnits.any((unit) => unit < 32 || unit > 126);

  bool matches(
    List<JsonLine> lines,
    double width,
    TextScaler scaler,
    bool wrap,
  ) =>
      identical(lines, this.lines) &&
      width == this.width &&
      scaler == this.scaler &&
      wrap == this.wrap;

  double extentOf(int index) => offsets[index + 1] - offsets[index];

  /// The line at [offset] from the top of the first one.
  int lineAt(double offset) {
    var low = 0;
    var high = lines.length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (offsets[middle] <= offset) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low;
  }
}

/// The visible lines of a [JsonController] as a sliver.
class SliverJsonLines extends StatelessWidget {
  const SliverJsonLines({
    required this.controller,
    required this.layout,
    required this.onTap,
    required this.onHold,
    super.key,
  });

  final JsonController controller;
  final JsonLineLayout layout;

  /// Only for screen readers. Holding a finger is up to the page, as it can
  /// drag over other rows.
  final void Function(int position) onHold;

  /// Without a [PointerDeviceKind] the tap came from a screen reader.
  final void Function(BuildContext row, int position, PointerDeviceKind? device)
  onTap;

  @override
  Widget build(BuildContext context) => _SliverPlacedList(
    layout: layout,
    delegate: SliverChildBuilderDelegate(
      childCount: layout.lines.length,
      addAutomaticKeepAlives: false,
      (context, position) => _JsonRow(
        controller: controller,
        line: layout.lines[position],
        minHeight: layout.minHeight,
        onTap: (context, device) => onTap(context, position, device),
        onHold: () => onHold(position),
      ),
    ),
  );
}

class _JsonRow extends StatefulWidget {
  const _JsonRow({
    required this.controller,
    required this.line,
    required this.minHeight,
    required this.onTap,
    required this.onHold,
  });

  final JsonController controller;
  final JsonLine line;
  final double minHeight;
  final void Function(BuildContext context, PointerDeviceKind? device) onTap;
  final VoidCallback onHold;

  @override
  State<_JsonRow> createState() => _JsonRowState();
}

class _JsonRowState extends State<_JsonRow> {
  PointerDeviceKind? _device;

  @override
  Widget build(BuildContext context) {
    final _JsonRow(:controller, :line, :minHeight) = widget;
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final node = line.node;
    final selected = controller.isSelected(line);
    final isMatch = !line.closing && controller.isMatch(node.index);
    final isCurrent = isMatch && controller.currentMatch == node.index;
    final canToggle = node.children.isNotEmpty && !line.closing;
    final expanded = canToggle && controller.isExpanded(node.index);
    final indent = _indent(line);

    final keyColor = jsonKeyColor(scheme);
    final valueColor = jsonValueColor(scheme, node.value);
    final hint = !node.isContainer && controller.recognize(node) != null
        ? recognizedStyle(valueColor)
        : const TextStyle();
    final mark = TextStyle(
      backgroundColor: isCurrent
          ? scheme.tertiary.withValues(alpha: .55)
          : scheme.tertiary.withValues(alpha: .25),
    );

    return Semantics(
      selected: selected,
      button: true,
      label: '${node.path}: ${line.text}',
      onLongPress: widget.onHold,
      child: Material(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: dark ? .45 : .6)
            : isCurrent
            ? scheme.tertiaryContainer.withValues(alpha: .35)
            : Colors.transparent,
        child: InkWell(
          // The arrow keys move between lines instead.
          canRequestFocus: false,
          onTapDown: (details) => _device = details.kind,
          onTap: () {
            widget.onTap(context, _device);
            _device = null;
          },
          child: Stack(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  indent + _chevronWidth,
                  _verticalPadding,
                  _rightPadding,
                  _verticalPadding,
                ),
                child: ExcludeSemantics(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        ..._highlighted(
                          line.prefix,
                          TextStyle(color: keyColor),
                          isMatch ? mark : null,
                        ),
                        ..._highlighted(
                          line.value,
                          TextStyle(color: valueColor).merge(hint),
                          isMatch ? mark : null,
                        ),
                        TextSpan(text: line.suffix),
                      ],
                    ),
                    style: inspectorMono.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    maxLines: controller.wrap ? null : 1,
                    overflow: controller.wrap
                        ? TextOverflow.clip
                        : TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (selected)
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  bottom: 0,
                  width: 3,
                  child: ColoredBox(color: scheme.primary),
                ),
              if (canToggle)
                // The whole margin toggles, not just the small arrow.
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: math.max(44, indent + _chevronWidth),
                  child: Tooltip(
                    message: '${expanded ? 'Collapse' : 'Expand'} ${node.key}',
                    // Holding is for selecting a range.
                    triggerMode: TooltipTriggerMode.manual,
                    child: InkWell(
                      canRequestFocus: false,
                      onTap: () => controller.toggle(node.index),
                      child: Padding(
                        padding: EdgeInsets.only(left: indent),
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: SizedBox(
                            width: _chevronWidth,
                            height: minHeight,
                            child: AnimatedRotation(
                              turns: expanded ? .25 : 0,
                              duration: const Duration(milliseconds: 150),
                              child: Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Iterable<TextSpan> _highlighted(
    String text,
    TextStyle style,
    TextStyle? mark,
  ) sync* {
    final query = widget.controller.query.toLowerCase();
    if (mark == null || query.isEmpty) {
      yield TextSpan(text: text, style: style);
      return;
    }
    final lower = text.toLowerCase();
    var from = 0;
    // Lower-casing can change the length of some scripts; skip marking those.
    if (lower.length == text.length) {
      for (
        var at = lower.indexOf(query);
        at >= 0;
        at = lower.indexOf(query, from)
      ) {
        if (at > from) {
          yield TextSpan(text: text.substring(from, at), style: style);
        }
        from = at + query.length;
        yield TextSpan(
          text: text.substring(at, from),
          style: style.merge(mark),
        );
      }
    }
    yield TextSpan(text: text.substring(from), style: style);
  }
}

class _SliverPlacedList extends SliverMultiBoxAdaptorWidget {
  const _SliverPlacedList({required super.delegate, required this.layout});

  final JsonLineLayout layout;

  @override
  RenderSliverMultiBoxAdaptor createRenderObject(BuildContext context) =>
      _RenderSliverPlacedList(
        childManager: context as SliverMultiBoxAdaptorElement,
        layout: layout,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSliverPlacedList renderObject,
  ) => renderObject.placement = layout;
}

class _RenderSliverPlacedList extends RenderSliverFixedExtentBoxAdaptor {
  _RenderSliverPlacedList({
    required super.childManager,
    required JsonLineLayout layout,
  }) : _placement = layout;

  JsonLineLayout _placement;
  set placement(JsonLineLayout value) {
    if (identical(value, _placement)) return;
    _placement = value;
    markNeedsLayout();
  }

  int get _count => _placement.lines.length;

  @override
  double? get itemExtent => null;

  @override
  ItemExtentBuilder get itemExtentBuilder =>
      (index, _) => index < _count ? _placement.extentOf(index) : null;

  @override
  double indexToLayoutOffset(double itemExtent, int index) =>
      _placement.offsets[math.min(index, _count)];

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset, double itemExtent) =>
      _placement.lineAt(scrollOffset);

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset, double itemExtent) =>
      _placement.lineAt(scrollOffset);

  @override
  double computeMaxScrollOffset(
    SliverConstraints constraints,
    double itemExtent,
  ) => _placement.offsets.last;

  @override
  double estimateMaxScrollOffset(
    SliverConstraints constraints, {
    int? firstIndex,
    int? lastIndex,
    double? leadingScrollOffset,
    double? trailingScrollOffset,
  }) => _placement.offsets.last;
}

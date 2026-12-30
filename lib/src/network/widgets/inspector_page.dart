import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../explorer/json_controller.dart';
import '../explorer/json_edit.dart';
import '../explorer/json_edit_card.dart';
import '../explorer/json_lines.dart';
import 'bar_parts.dart';
import 'collapsing_pages.dart';
import 'floating_bar.dart';
import 'inspector_fields.dart';
import 'row_selection.dart';
import 'title_bar.dart';

/// A scrolling page of fields and JSON with the floating bar over it.
class InspectorPage extends StatefulWidget {
  const InspectorPage({
    this.page,
    this.title,
    this.fields,
    this.json,
    this.content,
    this.idleAction,
    super.key,
  });

  /// Set for a page of [CollapsingPages].
  final CollapsingPage? page;

  /// Set for a page of its own, which gets a title bar and scrolls with the
  /// [PrimaryScrollController].
  final String? title;
  final FieldsController? fields;
  final JsonController? json;

  /// Slivers before the JSON lines. Field sections call the function with a row
  /// when it's selected.
  final List<Widget> Function(void Function(BuildContext row) onSelected)?
  content;

  /// Offered in the bar while nothing is selected, on pages without [json].
  final RowAction? idleAction;

  /// Copies [text] and confirms it in the bar of the page around [context].
  static void copy(BuildContext context, String text, String confirmation) {
    final page = context.findAncestorStateOfType<_InspectorPageState>();
    unawaited(page?._bar.currentState?.copy(text, confirmation, clear: false));
  }

  @override
  State<InspectorPage> createState() => _InspectorPageState();
}

class _InspectorPageState extends State<InspectorPage>
    with SingleTickerProviderStateMixin {
  final _view = GlobalKey();
  final _linesKey = GlobalKey();
  final _bar = GlobalKey<FloatingBarState>();
  final _focus = FocusNode(debugLabel: 'Inspector page');
  ScrollController? _ownScroll;
  JsonLineLayout? _layout;

  /// The lines above and below the part that is being edited.
  (JsonLineLayout, JsonLineLayout)? _aroundEdit;
  JsonEdit? _edit;
  final _editCard = GlobalKey();
  late final Ticker _ticker;
  var _lastTick = Duration.zero;
  Offset? _dragPosition;
  int? _dragLine;

  ScrollController get _scroll =>
      widget.page?.scroll ??
      (widget.title == null
          ? _ownScroll ??= ScrollController()
          : PrimaryScrollController.of(context));

  double get _pinned => widget.page != null
      ? pinnedTabsHeight(context)
      : widget.title != null
      ? titleBarHeight(context)
      : 0;

  Iterable<RowSelection> get _selections => [?widget.fields, ?widget.json];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _connect();
  }

  @override
  void didUpdateWidget(InspectorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _connect();
  }

  void _connect() {
    // One selection at a time: the bar can only act on one.
    widget.fields?.onSelect = () => widget.json?.clear();
    widget.json
      ?..onSelect = (() => widget.fields?.clear())
      ..onReveal = _scrollToLine;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _ownScroll?.dispose();
    _focus.dispose();
    super.dispose();
  }

  // Scrolling

  RenderSliver? get _lines =>
      _linesKey.currentContext?.findRenderObject() as RenderSliver?;

  RenderBox get _viewBox =>
      _view.currentContext!.findRenderObject()! as RenderBox;

  void _scrollToLine(int line) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final lines = _lines;
      final layout = _layout;
      if (!mounted || lines == null || layout == null) return;
      if (line >= layout.lines.length) return;
      final position = _scroll.position;
      final start = lines.constraints.precedingScrollExtent;
      final top = start + layout.offsets[line];
      final bottom = start + layout.offsets[line + 1];
      final room = math.max(
        60.0,
        position.viewportDimension - _pinned - floatingBarSpace(context),
      );
      final from = position.pixels + _pinned;
      if (top >= from && bottom <= from + room) return;
      final target = (top - _pinned - room * .3).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      // Animating past thousands of lines would build them all.
      if ((target - position.pixels).abs() > position.viewportDimension * 2) {
        position.jumpTo(target);
      } else {
        unawaited(
          position.animateTo(
            target,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    });
  }

  /// Moves a row out from under the bar that selecting it brought up.
  void _keepClear(BuildContext row) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !row.mounted) return;
      if (_selections.every((selection) => selection.isEmpty)) return;
      final box = row.findRenderObject()! as RenderBox;
      final top = box.localToGlobal(Offset.zero, ancestor: _viewBox).dy;
      final covered =
          top +
          box.size.height -
          (_viewBox.size.height - floatingBarSpace(context));
      final distance = math.min(covered, top - _pinned);
      if (distance <= 0) return;
      final position = _scroll.position;
      unawaited(
        position.animateTo(
          math.min(position.pixels + distance, position.maxScrollExtent),
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
        ),
      );
    });
  }

  // Selecting lines

  void _onTapLine(BuildContext row, int line, PointerDeviceKind? device) {
    final json = widget.json!;
    _focus.requestFocus();
    final keyboard = HardwareKeyboard.instance;
    if (device == PointerDeviceKind.mouse && keyboard.isShiftPressed) {
      json
        ..selectTo(line)
        ..endRange();
    } else {
      json.select(
        json.lines[line],
        add:
            json.isSelecting ||
            keyboard.isControlPressed ||
            keyboard.isMetaPressed,
      );
    }
    _keepClear(row);
  }

  void _onHoldLine(int line) => widget.json!
    ..startRange(line, add: true)
    ..endRange();

  /// Shows the start of a part that is now edited, if it was scrolled away.
  void _revealEdit() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final card = _editCard.currentContext;
      if (!mounted || card == null) return;
      final box = card.findRenderObject()! as RenderBox;
      final top = box.localToGlobal(Offset.zero, ancestor: _viewBox).dy;
      if (top < _pinned) {
        final position = _scroll.position;
        position.jumpTo(
          math.max(position.minScrollExtent, position.pixels + top - _pinned),
        );
      }
      _keepClear(card);
    });
  }

  int? _lineAt(Offset globalPosition, {bool nearest = false}) {
    final lines = _lines;
    final layout = _layout;
    if (lines == null || layout == null) return null;
    final y = _viewBox.globalToLocal(globalPosition).dy;
    final offset =
        _scroll.position.pixels + y - lines.constraints.precedingScrollExtent;
    if (!nearest &&
        (offset < 0 ||
            offset >= layout.offsets.last ||
            y < math.max(0, lines.constraints.overlap))) {
      return null;
    }
    return layout.lineAt(math.max(0, offset));
  }

  void _startDrag(LongPressStartDetails details) {
    final line = _lineAt(details.globalPosition);
    if (line == null) return;
    _focus.requestFocus();
    unawaited(HapticFeedback.mediumImpact());
    _dragPosition = details.globalPosition;
    _dragLine = line;
    widget.json!.startRange(line, add: true);
    _lastTick = Duration.zero;
    unawaited(_ticker.start());
  }

  void _moveDrag(LongPressMoveUpdateDetails details) {
    if (_dragLine == null) return;
    _dragPosition = details.globalPosition;
    _extendDrag();
  }

  /// Scrolls while a range is dragged near an edge, faster the closer it gets.
  void _onTick(Duration elapsed) {
    final seconds = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    final y = _viewBox.globalToLocal(_dragPosition!).dy;
    // The finger can't reach the edge itself: the tabs and the bar are there.
    final top = _pinned + 72;
    final bottom = _viewBox.size.height - floatingBarSpace(context) - 24;
    final depth = y > bottom ? y - bottom : math.min(0.0, y - top);
    if (depth == 0) return;
    final speed = (depth * 16).clamp(-1600.0, 1600.0);
    final position = _scroll.position;
    final target = (position.pixels + speed * seconds).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) return;
    position.jumpTo(target);
    _extendDrag();
  }

  void _extendDrag() {
    final position = _dragPosition;
    if (!mounted || position == null) return;
    final line = _lineAt(position, nearest: true);
    if (line == null || line == _dragLine) return;
    _dragLine = line;
    unawaited(HapticFeedback.selectionClick());
    widget.json!.extendRange(line);
  }

  void _endDrag() {
    if (_dragLine == null) return;
    _dragLine = null;
    _dragPosition = null;
    _ticker.stop();
    widget.json?.endRange();
  }

  // Keyboard

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent || !node.hasPrimaryFocus || keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final command = keyboard.isControlPressed || keyboard.isMetaPressed;
    final selection = _selections.where((s) => !s.isEmpty).firstOrNull;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.keyC && command && selection != null) {
      unawaited(
        _bar.currentState!.copy(
          selection.actions.map((action) => action.text).nonNulls.first(),
          'Copied',
          clear: false,
        ),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && selection != null) {
      selection.clear();
      return KeyEventResult.handled;
    }
    if (_selections.any((selection) => selection.edit != null)) {
      return KeyEventResult.ignored;
    }
    final json = widget.json;
    if (json?.tree == null) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.keyF && command) {
      // The bar shows a selection before the search.
      selection?.clear();
      json!.openSearch();
      return KeyEventResult.handled;
    }
    if (command) return KeyEventResult.ignored;
    final single = json!.singleNode;
    final handled = switch (key) {
      LogicalKeyboardKey.enter when json.onEdited != null && !json.isEmpty =>
        _startEdit(json),
      LogicalKeyboardKey.arrowDown => json.move(
        1,
        extend: keyboard.isShiftPressed,
      ),
      LogicalKeyboardKey.arrowUp => json.move(
        -1,
        extend: keyboard.isShiftPressed,
      ),
      LogicalKeyboardKey.arrowRight when single != null => _open(json, single),
      LogicalKeyboardKey.arrowLeft when single != null => _close(json, single),
      _ => false,
    };
    return handled ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  bool _startEdit(JsonController json) {
    json.startEdit();
    return true;
  }

  bool _open(JsonController json, int node) {
    if (json.tree!.nodes[node].children.isEmpty) return true;
    if (!json.isExpanded(node)) {
      json.toggle(node);
      return true;
    }
    return json.move(1);
  }

  bool _close(JsonController json, int node) {
    if (json.tree!.nodes[node].children.isNotEmpty && json.isExpanded(node)) {
      json.toggle(node);
    } else {
      json.selectParent();
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    onKeyEvent: _onKey,
    child: LayoutBuilder(
      builder: (context, constraints) => Stack(
        key: _view,
        children: [
          Positioned.fill(
            child: ListenableBuilder(
              listenable: Listenable.merge(_selections),
              builder: (context, _) =>
                  _buildScrollView(context, constraints.maxWidth),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FloatingBar(
              key: _bar,
              selections: _selections.toList(),
              json: widget.json,
              idleAction: widget.idleAction,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _buildScrollView(BuildContext context, double width) {
    final json = widget.json;
    final hasLines = json?.tree != null;
    final isEditing = json?.edit != null;
    // Only one change at a time.
    final isFieldEdited = widget.fields?.edit != null;
    final slivers = CustomScrollView(
      controller: _scroll,
      slivers: [
        ...?widget.page?.leading,
        if (widget.title case final title?)
          PinnedHeaderSliver(child: PinnedTitleBar(title, scroll: _scroll)),
        ...?widget.content?.call(_keepClear),
        if (isEditing)
          ..._buildEdit(context, json!, width)
        else if (hasLines)
          SliverIgnorePointer(
            ignoring: isFieldEdited,
            sliver: SliverOpacity(
              opacity: isFieldEdited ? .5 : 1,
              sliver: SliverJsonLines(
                key: _linesKey,
                controller: json!,
                layout: _layoutFor(
                  json,
                  width,
                  MediaQuery.textScalerOf(context),
                ),
                onTap: _onTapLine,
                onHold: _onHoldLine,
              ),
            ),
          ),
        SliverPageEnd(
          minimum: floatingBarSpace(context),
          metrics: widget.page?.metrics,
        ),
      ],
    );
    // Long bodies need a scrollbar to drag, on phones too.
    final view = ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: Scrollbar(controller: _scroll, interactive: true, child: slivers),
    );
    final canDrag = hasLines && !isEditing && !isFieldEdited;
    // Always here, as adding it later would rebuild the scroll view.
    return GestureDetector(
      onLongPressStart: canDrag ? _startDrag : null,
      onLongPressMoveUpdate: canDrag ? _moveDrag : null,
      onLongPressUp: canDrag ? _endDrag : null,
      onLongPressCancel: canDrag ? _endDrag : null,
      child: view,
    );
  }

  /// The edited part in place of its lines. The others can only be read.
  List<Widget> _buildEdit(
    BuildContext context,
    JsonController json,
    double width,
  ) {
    final edit = json.edit!;
    final before = _layout;
    final layout = _layoutFor(json, width, MediaQuery.textScalerOf(context));
    final isNew = !identical(edit, _edit);
    if (isNew || !identical(before, layout)) {
      final (first, last) = json.editedLines;
      _aroundEdit = (
        JsonLineLayout.part(layout, 0, first),
        JsonLineLayout.part(layout, last + 1, layout.lines.length),
      );
    }
    if (isNew) {
      _edit = edit;
      _revealEdit();
    }
    final (above, below) = _aroundEdit!;
    Widget lines(JsonLineLayout layout) => SliverIgnorePointer(
      sliver: SliverOpacity(
        opacity: .5,
        sliver: SliverJsonLines(
          controller: json,
          layout: layout,
          onTap: (_, _, _) {},
          onHold: (_) {},
        ),
      ),
    );
    return [
      lines(above),
      SliverToBoxAdapter(
        child: JsonEditCard(
          edit,
          key: _editCard,
          pinnedAbove: _pinned,
          onApply: json.applyEdit,
          onCancel: json.cancelEdit,
        ),
      ),
      lines(below),
    ];
  }

  JsonLineLayout _layoutFor(
    JsonController json,
    double width,
    TextScaler scaler,
  ) {
    final layout = _layout;
    if (layout != null &&
        layout.matches(json.lines, width, scaler, json.wrap)) {
      return layout;
    }
    return _layout = JsonLineLayout(
      lines: json.lines,
      width: width,
      scaler: scaler,
      wrap: json.wrap,
    );
  }
}

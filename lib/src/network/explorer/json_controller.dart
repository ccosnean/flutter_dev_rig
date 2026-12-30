import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../widgets/row_selection.dart';
import 'decoded_sheet.dart';
import 'json_edit.dart';

/// Expansion, search and selection for one JSON text.
///
/// Selecting a node selects everything in it, and replaces the selection unless
/// [isSelecting]. A range covers exactly the lines dragged over, which may cut
/// through objects.
class JsonController extends ChangeNotifier implements RowSelection {
  JsonController(this.text, {this.policy, this.onEdited}) {
    try {
      final tree = JsonTreeModel(text)..expandAll(maxContainers: 50000);
      _tree = tree;
      _measure(tree);
      _refreshLines();
    } on FormatException {
      _tree = null;
    }
  }

  final String text;
  final RedactionPolicy? policy;

  /// Gets the new text after a change. Null when it can't be changed.
  final void Function(String text)? onEdited;

  /// Null when [text] isn't JSON, or exceeds the explorer limits.
  JsonTreeModel? get tree => _tree;
  JsonTreeModel? _tree;

  List<JsonLine> get lines => _lines;
  var _lines = const <JsonLine>[];

  /// Where each visible line is in [lines], by line ID.
  final _positions = <int, int>{};

  bool get wrap => _wrap;
  var _wrap = true;

  /// Called when a node should be scrolled into view.
  void Function(int line)? onReveal;

  /// Called when rows become selected, so other selections can be cleared.
  VoidCallback? onSelect;

  // Nodes are numbered in reading order, so a node's subtree is the numbers
  // from its own up to _end. _linesBefore counts fully expanded lines.
  late final List<int> _end;
  late final List<int> _linesBefore;

  void _measure(JsonTreeModel tree) {
    final nodes = tree.nodes;
    _end = List.filled(nodes.length, 0);
    for (var i = nodes.length - 1; i >= 0; i--) {
      _end[i] = nodes[i].children.isEmpty
          ? i + 1
          : _end[nodes[i].children.last];
    }
    _linesBefore = List.filled(nodes.length + 1, 0);
    for (var i = 0; i < nodes.length; i++) {
      _linesBefore[i + 1] =
          _linesBefore[i] + (nodes[i].children.isEmpty ? 1 : 2);
    }
  }

  void _refreshLines() {
    _lines = _tree!.lines;
    _positions.clear();
    for (final (position, line) in _lines.indexed) {
      _positions[lineId(line)] = position;
    }
  }

  /// Identifies a line across expanding and collapsing.
  static int lineId(JsonLine line) =>
      line.node.index * 2 + (line.closing ? 1 : 0);

  bool _isInside(int node, int root) => node >= root && node < _end[root];

  // Expansion

  bool isExpanded(int node) => _tree!.expanded.contains(node);

  void toggle(int node) {
    _tree!.toggle(node);
    _refreshLines();
    notifyListeners();
  }

  void expandAll() {
    _tree!.expandAll(maxContainers: 50000);
    _refreshLines();
    notifyListeners();
  }

  void collapseAll() {
    _tree!.expanded
      ..clear()
      ..add(0);
    _refreshLines();
    notifyListeners();
  }

  /// Shows the text like [other], which it's an edited version of.
  void continueFrom(JsonController other) {
    _wrap = other._wrap;
    final (tree, before) = (_tree, other._tree);
    if (tree == null || before == null) return;
    final collapsed = {
      for (final node in before.nodes)
        if (node.isContainer && !before.expanded.contains(node.index))
          node.pointer,
    };
    if (collapsed.isEmpty) return;
    tree.expanded.removeWhere(
      (node) => collapsed.contains(tree.nodes[node].pointer),
    );
    _refreshLines();
  }

  void toggleWrap() {
    _wrap = !_wrap;
    notifyListeners();
  }

  void _reveal(int node) {
    final before = _tree!.expanded.length;
    _tree!.reveal(node);
    if (_tree!.expanded.length != before) _refreshLines();
    onReveal?.call(_positions[node * 2]!);
  }

  // Search

  bool get isSearching => _searching;
  var _searching = false;
  String get query => _query;
  var _query = '';
  List<int> get matches => _matches;
  var _matches = const <int>[];
  var _matchSet = const <int>{};
  int get matchIndex => _matchIndex;
  var _matchIndex = 0;

  int? get currentMatch => _matches.isEmpty ? null : _matches[_matchIndex];
  bool isMatch(int node) => _matchSet.contains(node);

  void openSearch() {
    if (_tree == null) return;
    _searching = true;
    notifyListeners();
  }

  void closeSearch() {
    _searching = false;
    find('');
  }

  void find(String term) {
    _query = term.trim();
    _matches = _tree!.search(term);
    _matchSet = _matches.toSet();
    _matchIndex = 0;
    if (_matches.isNotEmpty) _reveal(_matches.first);
    notifyListeners();
  }

  void nextMatch(int step) {
    if (_matches.isEmpty) return;
    _matchIndex = (_matchIndex + step) % _matches.length;
    _reveal(_matches[_matchIndex]);
    notifyListeners();
  }

  // Selection

  final _roots = <int>{};
  var _range = <int>{};
  var _rangeBase = const <int>{};

  /// Where a range starts, and the line last selected or extended to.
  int? _anchor;
  int? _head;

  /// Whether taps add and remove rows, which starts by holding one. It ends when
  /// nothing is selected.
  bool get isSelecting => _selecting;
  var _selecting = false;

  int? _rootOf(int node) {
    for (int? at = node; at != null; at = _tree!.nodes[at].parent) {
      if (_roots.contains(at)) return at;
    }
    return null;
  }

  bool isSelected(JsonLine line) =>
      _range.contains(lineId(line)) || _rootOf(line.node.index) != null;

  /// Selects the node on [line] with everything in it.
  ///
  /// With [add] it joins the selection. Doing it again removes it, and picking something inside a selected node narrows down to that.
  void select(JsonLine line, {required bool add}) {
    final node = line.node.index;
    _anchor = _head = lineId(line);
    if (!add) {
      _selecting = false;
      final wasOnlyThis =
          _range.isEmpty && _roots.length == 1 && _roots.contains(node);
      _roots.clear();
      _range = {};
      if (!wasOnlyThis) _roots.add(node);
    } else if (!_roots.remove(node)) {
      final root = _rootOf(node);
      if (root != null) {
        _roots
          ..remove(root)
          ..add(node);
      } else if (_range.contains(lineId(line))) {
        _range.removeWhere((id) => _isInside(id ~/ 2, node));
      } else {
        _roots
          ..removeWhere((other) => _isInside(other, node))
          ..add(node);
      }
    }
    _selectionChanged();
  }

  /// Starts a range at the line at [position]. With [add] it joins the
  /// selection instead of replacing it, and so do taps from then on.
  void startRange(int position, {required bool add}) {
    _selecting = add;
    if (!add) {
      _roots.clear();
      _range = {};
    }
    _rangeBase = _range;
    _anchor = lineId(_lines[position]);
    extendRange(position);
  }

  /// Selects every line from the start of the range to [position].
  void extendRange(int position) {
    final anchor = _positions[_anchor];
    if (anchor == null) return startRange(position, add: false);
    final (from, to) = anchor < position
        ? (anchor, position)
        : (position, anchor);
    final range = {..._rangeBase};
    for (var i = from; i <= to; i++) {
      final line = _lines[i];
      final node = line.node;
      range.add(lineId(line));
      // Without dragging, a row stands for everything in it, like for a tap. A
      // collapsed one always does.
      final isHeld = _selecting && from == to;
      if (node.children.isEmpty ||
          !isHeld && (line.closing || isExpanded(node.index))) {
        continue;
      }
      for (var inside = node.index; inside < _end[node.index]; inside++) {
        range.add(inside * 2);
        if (_tree!.nodes[inside].children.isNotEmpty) range.add(inside * 2 + 1);
      }
    }
    _range = range;
    _head = lineId(_lines[position]);
    _selectionChanged();
  }

  /// Selects from the last selected line to the one at [position].
  void selectTo(int position) {
    if (_positions[_anchor] == null) return startRange(position, add: false);
    _roots.clear();
    _rangeBase = const {};
    extendRange(position);
  }

  /// Turns a range that covers exactly one node into that node.
  void endRange() {
    if (_selecting && _anchor != null && _anchor == _head) {
      final node = _anchor! ~/ 2;
      _range = {..._rangeBase};
      if (_rootOf(node) == null) {
        _range.removeWhere((id) => _isInside(id ~/ 2, node));
        _roots
          ..removeWhere((other) => _isInside(other, node))
          ..add(node);
      }
      _rangeBase = const {};
      notifyListeners();
      return;
    }
    _rangeBase = const {};
    if (_roots.isNotEmpty || _range.isEmpty) return;
    final node = _range.reduce((a, b) => a < b ? a : b) ~/ 2;
    if (_range.length == _lineCount(node) &&
        _range.every((id) => _isInside(id ~/ 2, node))) {
      _range = {};
      _roots.add(node);
      notifyListeners();
    }
  }

  void selectParent() {
    final parent = _tree!.nodes[_roots.single].parent;
    if (parent == null) return;
    _roots
      ..clear()
      ..add(parent);
    _selectionChanged();
    _reveal(parent);
  }

  /// Moves a single selection for the keyboard. Returns false if it can't.
  bool move(int step, {bool extend = false}) {
    final from = _positions[_head];
    // The first press selects the first line.
    if (from == null && step < 0) return false;
    var to = from == null ? 0 : from + step;
    // Closing brackets only matter when extending line by line.
    while (!extend && to >= 0 && to < _lines.length && _lines[to].closing) {
      to += step;
    }
    if (to < 0 || to >= _lines.length) return true;
    if (extend) {
      selectTo(to);
    } else {
      select(_lines[to], add: false);
    }
    onReveal?.call(to);
    return true;
  }

  int? get singleNode =>
      _range.isEmpty && _roots.length == 1 ? _roots.single : null;

  void _selectionChanged() {
    if (isEmpty) _selecting = false;
    if (!isEmpty) onSelect?.call();
    notifyListeners();
  }

  // Editing

  @override
  JsonEdit? get edit => _edit;
  JsonEdit? _edit;

  /// The lines that [edit] is about.
  (int, int) get editedLines {
    final JsonPart(:first, :last) = _edit!.part;
    final closing = _positions[last * 2 + 1];
    return (_positions[first * 2]!, closing ?? _positions[last * 2]!);
  }

  /// What is changed together when the selection is edited. It can be more than
  /// the selection, because half an object can't be edited.
  JsonPart get _selectedPart {
    final nodes = _roots.followedBy(_range.map((id) => id ~/ 2));
    return _tree!.partAround(nodes.reduce(math.min), nodes.reduce(math.max));
  }

  int _partLineCount(JsonPart part) =>
      _linesBefore[_end[part.last]] - _linesBefore[part.first];

  void startEdit() {
    final part = _selectedPart;
    _tree!.reveal(part.first);
    _refreshLines();
    _edit = JsonEdit(_tree!, part);
    notifyListeners();
  }

  @override
  void cancelEdit() {
    final edit = _edit;
    if (edit == null) return;
    _edit = null;
    notifyListeners();
    // Its text field is still on screen in this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => edit.dispose());
  }

  @override
  void applyEdit() {
    if (_edit case final edit? when edit.canApply) onEdited!(edit.result);
  }

  @override
  void dispose() {
    _edit?.dispose();
    super.dispose();
  }

  /// The selected nodes, or null if there are only parts of some.
  Set<int>? get _removable {
    final result = {..._roots};
    final nodes = {for (final id in _range) id ~/ 2}.toList()..sort();
    var end = 0;
    for (final node in nodes) {
      if (node < end || _rootOf(node) != null) continue;
      end = _end[node];
      for (var inside = node; inside < end; inside++) {
        if (_rootOf(inside) != null) continue;
        if (!_range.contains(inside * 2) ||
            _tree!.nodes[inside].children.isNotEmpty &&
                !_range.contains(inside * 2 + 1)) {
          return null;
        }
      }
      result.add(node);
    }
    return result.contains(0) ? null : result;
  }

  RowAction? get _removeAction => switch (_removable) {
    final nodes? when onEdited != null => RowAction(
      'Remove',
      Icons.delete_outline,
      (_) => onEdited!(_tree!.removeAll(nodes)),
    ),
    _ => null,
  };

  int _lineCount(int node) => _linesBefore[_end[node]] - _linesBefore[node];

  int get selectedLineCount =>
      _roots.fold(0, (sum, node) => sum + _lineCount(node)) +
      _range.where((id) => _rootOf(id ~/ 2) == null).length;

  /// The selected lines as shown, without the indentation they share.
  String get selectedLines {
    final selected = _tree!.subtreeLines(0).where(isSelected).toList();
    final margin = selected.fold(
      64,
      (least, line) => line.node.depth < least ? line.node.depth : least,
    );
    return [
      for (final (i, line) in selected.indexed)
        '${'  ' * (line.node.depth - margin)}${line.prefix}${line.value}'
            '${i == selected.length - 1 ? '' : line.suffix}',
    ].join('\n');
  }

  /// Text is copied without quotes, ready to paste.
  String _valueOf(int node) {
    final value = _tree!.nodes[node].value;
    return value is String ? value : _tree!.copyValue(node);
  }

  String get copyText => switch (singleNode) {
    final node? => _valueOf(node),
    null => selectedLines,
  };

  @override
  bool get isEmpty => _roots.isEmpty && _range.isEmpty;

  @override
  String get title => switch (singleNode) {
    final node? => _tree!.nodes[node].path,
    null =>
      selectedLineCount == 1 ? '1 line' : '$selectedLineCount lines selected',
  };

  RecognizedValue? get _recognized {
    final node = singleNode;
    if (node == null || _tree!.nodes[node].isContainer) return null;
    return recognize(_tree!.nodes[node]);
  }

  final _recognizedNodes = <int, RecognizedValue?>{};

  /// Values worth decoding or explaining. Others only have copy actions.
  RecognizedValue? recognize(JsonNode node) =>
      // Rows ask for this whenever they are drawn.
      _recognizedNodes.putIfAbsent(node.index, () {
        final value = recognizeValue(node.value, key: node.key, policy: policy);
        return value?.reading == null && value?.decode == null ? null : value;
      });

  /// Opens what a text that isn't JSON contains, such as a single token.
  late final RowAction? decodeText = tree == null
      ? decodeAction(
          recognizeValue(text.trim(), policy: policy),
          policy: policy,
        )
      : null;

  @override
  String? get detail =>
      _recognized?.reading ??
      (_selecting && singleNode != null ? 'Tap more rows to add them' : null);

  @override
  List<RowAction> get actions {
    final single = singleNode;
    if (single == null) {
      return [
        if (onEdited != null)
          RowAction(
            switch (_partLineCount(_selectedPart)) {
              1 => 'Edit line',
              final count => 'Edit $count lines',
            },
            Icons.edit_outlined,
            (_) => startEdit(),
          ),
        RowAction.copy(
          selectedLineCount == 1
              ? 'Copy line'
              : 'Copy $selectedLineCount lines',
          Icons.copy,
          () => selectedLines,
        ),
        ?_removeAction,
      ];
    }
    final node = _tree!.nodes[single];
    return [
      if (onEdited != null)
        RowAction('Edit', Icons.edit_outlined, (_) => startEdit()),
      RowAction.copy(
        node.value is Map
            ? 'Copy object'
            : node.value is List
            ? 'Copy array'
            : 'Copy value',
        Icons.copy,
        () => _valueOf(single),
      ),
      if (onEdited == null)
        RowAction.copy('Copy line', Icons.short_text, () {
          final line = _tree!.subtreeLines(single).first;
          return '${line.prefix}${line.value}';
        }),
      ?decodeAction(_recognized, policy: policy),
      if (node.children.isNotEmpty)
        isExpanded(single)
            ? RowAction('Collapse', Icons.unfold_less, (_) => toggle(single))
            : RowAction('Expand', Icons.unfold_more, (_) => toggle(single)),
    ];
  }

  @override
  List<RowAction> get moreActions {
    final single = singleNode;
    if (single == null) return const [];
    final node = _tree!.nodes[single];
    return [
      ?_removeAction,
      if (node.parent != null)
        RowAction('Select parent', Icons.north_west, (_) => selectParent()),
      if (node.parent != null)
        RowAction.copy('Copy key', Icons.label_outline, () => node.key),
      RowAction.copy('Copy JSONPath', Icons.route, () => node.path),
      RowAction.copy(
        'Copy JSON Pointer',
        Icons.arrow_outward,
        () => node.pointer,
      ),
    ];
  }

  @override
  void clear() {
    if (isEmpty) return;
    _roots.clear();
    _range = {};
    _anchor = null;
    _head = null;
    _selecting = false;
    notifyListeners();
  }

  /// The whole text, formatted when it's JSON.
  String get formatted => _tree == null
      ? text
      : const JsonEncoder.withIndent('  ').convert(_tree!.nodes.first.value);
}

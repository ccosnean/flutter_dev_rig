import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import '../widgets/copy_action.dart';
import 'jwt_details.dart';

/// Fully expanded pretty JSON with lazy rows and bounded indexing.
class JsonExplorer extends StatefulWidget {
  const JsonExplorer({required this.text, this.redactionPolicy, super.key});
  final RedactionPolicy? redactionPolicy;
  final String text;
  @override
  State<JsonExplorer> createState() => _JsonExplorerState();
}

class _JsonExplorerState extends State<JsonExplorer> {
  JsonTreeModel? _tree;
  String? _error;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  Timer? _debounce;
  var _selected = 0;
  var _match = 0;
  var _matches = <int>[];
  var _wrap = true;
  double Function(int)? _lineOffset;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(JsonExplorer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _parse();
  }

  void _parse() {
    _error = null;
    _selected = 0;
    _matches = [];
    _match = 0;
    try {
      _tree = JsonTreeModel(widget.text)..expandAll(maxContainers: 50000);
    } on FormatException {
      _tree = null;
      _error = 'This preview is not navigable JSON, or exceeds explorer limits. Read it as text below.';
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _find(String term) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || _tree == null) return;
      setState(() {
        _matches = _tree!.search(term);
        _match = 0;
      });
      if (_matches.isNotEmpty) _select(_matches.first);
    });
  }

  void _select(int index) {
    setState(() {
      _selected = index;
      _tree!.reveal(index);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final visible = _tree!.lines.indexWhere(
        (line) => line.node.index == index && !line.closing,
      );
      final offset = (_lineOffset?.call(visible) ?? visible * 26.0).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      _scroll.jumpTo(offset);
    });
  }

  void _next(int delta) {
    if (_matches.isEmpty) return;
    setState(() => _match = (_match + delta) % _matches.length);
    _select(_matches[_match]);
  }

  KeyEventResult _key(FocusNode focus, KeyEvent event) {
    if (event is! KeyDownEvent || _tree == null) return KeyEventResult.ignored;
    final tree = _tree!;
    final visible = tree.visible;
    final position = visible.indexOf(_selected);
    final node = tree.nodes[_selected];
    if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
        event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _select(
        visible[(position +
                (event.logicalKey == LogicalKeyboardKey.arrowDown ? 1 : -1))
            .clamp(0, visible.length - 1)],
      );
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      if (!tree.expanded.contains(_selected)) {
        setState(() => tree.expanded.add(_selected));
      } else if (node.children.isNotEmpty) {
        _select(node.children.first);
      }
    } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      if (tree.expanded.contains(_selected)) {
        setState(() => tree.expanded.remove(_selected));
      } else if (node.parent != null) {
        _select(node.parent!);
      }
    } else if (event.logicalKey == LogicalKeyboardKey.keyC &&
        (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed)) {
      unawaited(copyInspectorText(context, tree.copyValue(_selected)));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _recognize(JsonNode node, RecognizedValue recognized) async {
    if (recognized.kind == RecognizedKind.jwt &&
        node.value != CaptureSanitizer.jwtMarker) {
      await showJwtInspector(context, node.value! as String);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(recognized.label),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: SelectableText(recognized.detail),
          ),
        ),
        actions: [
          if (recognized.kind == RecognizedKind.base64)
            TextButton(
              onPressed: () {
                final decoded = decodeBase64Preview(
                  node.value! as String,
                  policy: widget.redactionPolicy,
                );
                Navigator.pop(context);
                unawaited(
                  showDialog<void>(
                    context: this.context,
                    builder: (context) => AlertDialog(
                      title: const Text('Decoded preview'),
                      content: SingleChildScrollView(
                        child: SelectableText(decoded),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                );
              },
              child: Text(
                widget.redactionPolicy?.enabled == false
                    ? 'Decode preview'
                    : 'Decode safe preview',
              ),
            ),
          if (recognized.kind != RecognizedKind.jwt &&
              recognized.kind != RecognizedKind.base64)
            TextButton(
              onPressed: () => copyInspectorText(context, recognized.detail),
              child: const Text('Copy interpretation'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_tree == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
            SelectableText(widget.text, style: inspectorMono),
          ],
        ),
      );
    }
    final tree = _tree!;
    final rows = tree.lines;
    final selected = tree.nodes[_selected];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: _find,
                  decoration: const InputDecoration(
                    hintText: 'Find keys or values',
                    hintMaxLines: 1,
                    prefixIcon: Icon(Icons.search, size: 18),
                    isDense: true,
                  ),
                ),
              ),
              if (_search.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    _matches.isEmpty
                        ? '0'
                        : '${_match + 1}/${_matches.length}${_matches.length == 500 ? '+' : ''}',
                    style: inspectorMono,
                  ),
                ),
              IconButton(
                tooltip: 'Previous JSON match',
                onPressed: _matches.isEmpty ? null : () => _next(-1),
                icon: const Icon(Icons.keyboard_arrow_up),
              ),
              IconButton(
                tooltip: 'Next JSON match',
                onPressed: _matches.isEmpty ? null : () => _next(1),
                icon: const Icon(Icons.keyboard_arrow_down),
              ),
              PopupMenuButton<String>(
                tooltip: 'JSON actions',
                onSelected: (action) {
                  if (action == 'copy') {
                    unawaited(
                      copyInspectorText(
                        context,
                        widget.text,
                        label: 'JSON copied',
                      ),
                    );
                    return;
                  }
                  setState(() {
                    if (action == 'collapse') {
                      tree.expanded
                        ..clear()
                        ..add(0);
                      _selected = 0;
                    }
                    if (action == 'expand') {
                      tree.expandAll(maxContainers: 50000);
                    }
                    if (action == 'wrap') _wrap = !_wrap;
                  });
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'expand',
                    child: Text('Expand all'),
                  ),
                  const PopupMenuItem(
                    value: 'collapse',
                    child: Text('Collapse all'),
                  ),
                  PopupMenuItem(
                    value: 'wrap',
                    child: Text(
                      _wrap ? 'Disable wrapping' : 'Wrap long values',
                    ),
                  ),
                  const PopupMenuItem(value: 'copy', child: Text('Copy JSON')),
                ],
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  selected.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: inspectorMono,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Copy JSONPath',
                onPressed: () => copyInspectorText(context, selected.path),
                icon: const Icon(Icons.copy, size: 15),
              ),
            ],
          ),
        ),
        Expanded(
          child: Focus(
            focusNode: _focus,
            onKeyEvent: _key,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scaler = MediaQuery.textScalerOf(context);
                final scheme = Theme.of(context).colorScheme;
                final style = inspectorMono.copyWith(
                  fontSize: 13,
                  color: scheme.onSurface,
                  height: 1.5,
                );
                final minimumHeight = math.max(
                  26.0,
                  scaler.scale(13) * 1.5 + 6,
                );
                final heights = <int, double>{};
                double indent(JsonLine line) =>
                    6 + math.min(line.node.depth, 10) * 16.0;
                // Reserve the same action area on every line so wrapping stays
                // stable when selecting or hovering nodes.
                double height(int index) {
                  if (!_wrap) return minimumHeight;
                  return heights.putIfAbsent(index, () {
                    final line = rows[index];
                    final painter = TextPainter(
                      text: TextSpan(text: line.text, style: style),
                      textDirection: TextDirection.ltr,
                      textScaler: scaler,
                    );
                    painter.layout(
                      maxWidth: math.max(
                        20,
                        constraints.maxWidth - indent(line) - 84,
                      ),
                    );
                    final result = math.max(minimumHeight, painter.height + 6);
                    painter.dispose();
                    return result;
                  });
                }

                _lineOffset = (index) => _wrap
                    ? List.generate(
                        index,
                        height,
                      ).fold<double>(0, (sum, value) => sum + value)
                    : index * minimumHeight;
                return ListView.builder(
                  controller: _scroll,
                  itemCount: rows.length,
                  itemExtent: _wrap ? null : minimumHeight,
                  itemExtentBuilder: _wrap ? (index, _) => height(index) : null,
                  itemBuilder: (context, index) {
                    final line = rows[index];
                    final node = line.node;
                    final recognized = node.isContainer || line.closing
                        ? null
                        : recognizeValue(
                            node.value,
                            key: node.key,
                            policy: widget.redactionPolicy,
                          );
                    final highlighted =
                        !line.closing && _matches.contains(node.index);
                    final selected = !line.closing && node.index == _selected;
                    final color = node.value is String
                        ? (scheme.brightness == Brightness.dark
                              ? Colors.greenAccent.shade100
                              : Colors.teal.shade800)
                        : node.value is num
                        ? (scheme.brightness == Brightness.dark
                              ? Colors.orange.shade200
                              : Colors.deepOrange.shade800)
                        : node.value is bool
                        ? scheme.primary
                        : scheme.onSurfaceVariant;
                    return Semantics(
                      selected: selected,
                      button: !line.closing,
                      label: '${node.path}: ${line.text}',
                      child: Material(
                        color: selected
                            ? scheme.primaryContainer.withValues(alpha: .4)
                            : highlighted
                            ? scheme.tertiaryContainer.withValues(alpha: .4)
                            : Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            _focus.requestFocus();
                            setState(() => _selected = node.index);
                          },
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: indent(line),
                              right: 4,
                              top: 3,
                              bottom: 3,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 24,
                                  height: minimumHeight - 6,
                                  child:
                                      node.isContainer &&
                                          node.children.isNotEmpty &&
                                          !line.closing
                                      ? IconButton(
                                          tooltip:
                                              '${tree.expanded.contains(node.index) ? 'Collapse' : 'Expand'} ${node.key}',
                                          padding: EdgeInsets.zero,
                                          iconSize: 16,
                                          onPressed: () => setState(() {
                                            _selected = node.index;
                                            tree.toggle(node.index);
                                          }),
                                          icon: Icon(
                                            tree.expanded.contains(node.index)
                                                ? Icons.expand_more
                                                : Icons.chevron_right,
                                          ),
                                        )
                                      : null,
                                ),
                                Expanded(
                                  child: RichText(
                                    textScaler: scaler,
                                    maxLines: _wrap ? null : 1,
                                    overflow: _wrap
                                        ? TextOverflow.clip
                                        : TextOverflow.ellipsis,
                                    text: TextSpan(
                                      style: style,
                                      children: [
                                        TextSpan(
                                          text: line.prefix,
                                          style: TextStyle(
                                            color:
                                                scheme.brightness ==
                                                    Brightness.dark
                                                ? const Color(0xffa9c7ff)
                                                : const Color(0xff3858a0),
                                          ),
                                        ),
                                        TextSpan(
                                          text: line.value,
                                          style: TextStyle(
                                            color: node.isContainer
                                                ? scheme.onSurfaceVariant
                                                : color,
                                          ),
                                        ),
                                        TextSpan(text: line.suffix),
                                      ],
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 28,
                                  height: minimumHeight - 6,
                                  child: recognized == null
                                      ? null
                                      : IconButton(
                                          padding: EdgeInsets.zero,
                                          tooltip:
                                              'Inspect ${recognized.label}',
                                          iconSize: 16,
                                          icon: Icon(
                                            recognized.kind ==
                                                    RecognizedKind.jwt
                                                ? Icons.data_object
                                                : Icons.auto_awesome_outlined,
                                          ),
                                          onPressed: () =>
                                              _recognize(node, recognized),
                                        ),
                                ),
                                SizedBox(
                                  width: 28,
                                  height: minimumHeight - 6,
                                  child: line.closing
                                      ? null
                                      : PopupMenuButton<String>(
                                          tooltip: 'Actions for ${node.key}',
                                          iconSize: 16,
                                          padding: EdgeInsets.zero,
                                          onSelected: (action) =>
                                              copyInspectorText(
                                                context,
                                                switch (action) {
                                                  'path' => node.path,
                                                  'pointer' => node.pointer,
                                                  'key' => node.key,
                                                  _ => tree.copyValue(
                                                    node.index,
                                                  ),
                                                },
                                              ),
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(
                                              value: 'value',
                                              child: Text(
                                                'Copy value / subtree',
                                              ),
                                            ),
                                            PopupMenuItem(
                                              value: 'key',
                                              child: Text('Copy key'),
                                            ),
                                            PopupMenuItem(
                                              value: 'path',
                                              child: Text('Copy JSONPath'),
                                            ),
                                            PopupMenuItem(
                                              value: 'pointer',
                                              child: Text('Copy JSON Pointer'),
                                            ),
                                          ],
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${rows.length} lines · ${tree.nodes.length} nodes',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
              const Text('Arrow keys', style: TextStyle(fontSize: 10)),
            ],
          ),
        ),
      ],
    );
  }
}

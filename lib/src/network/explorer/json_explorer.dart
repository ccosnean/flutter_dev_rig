import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../widgets/inspector_page.dart';
import 'json_controller.dart';
import 'plain_text_body.dart';

/// Fully expanded pretty JSON with search and multi-line selection.
///
/// Tap a line to select it, which for an object or array is everything in it.
/// Hold one to select several, by dragging or with more taps.
class JsonExplorer extends StatefulWidget {
  const JsonExplorer({required this.text, this.redactionPolicy, super.key});

  final RedactionPolicy? redactionPolicy;
  final String text;

  @override
  State<JsonExplorer> createState() => _JsonExplorerState();
}

class _JsonExplorerState extends State<JsonExplorer> {
  late var _json = _create();

  JsonController _create() =>
      JsonController(widget.text, policy: widget.redactionPolicy);

  @override
  void didUpdateWidget(JsonExplorer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text == widget.text &&
        oldWidget.redactionPolicy == widget.redactionPolicy) {
      return;
    }
    _json.dispose();
    _json = _create();
  }

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InspectorPage(
    json: _json,
    content: (_) => [
      if (_json.tree == null)
        SliverToBoxAdapter(
          child: PlainTextBody(widget.text, note: notJsonNote),
        ),
    ],
  );
}

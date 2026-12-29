import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../widgets/bar_parts.dart';
import '../widgets/inspector_page.dart';
import '../widgets/row_selection.dart';
import 'json_controller.dart';
import 'plain_text_body.dart';

/// Opens what [value] contains, or null when there is nothing more to see.
RowAction? decodeAction(RecognizedValue? value, {RedactionPolicy? policy}) {
  final decode = value?.decode;
  if (value == null || decode == null) return null;
  return RowAction(
    value.action,
    value.kind == RecognizedKind.jwt ? Icons.key_outlined : Icons.data_object,
    (context) => showDecodedValue(context, decode(), policy: policy),
  );
}

/// Shows [value] in a sheet with the same rows and actions as a body, so values
/// inside it can be decoded too.
Future<void> showDecodedValue(
  BuildContext context,
  DecodedValue value, {
  RedactionPolicy? policy,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  // The title bar would paint over the round corners.
  clipBehavior: Clip.antiAlias,
  // The title bar has the color of a page.
  backgroundColor: Theme.of(context).colorScheme.surface,
  builder: (context) => _DecodedSheet(value, policy),
);

class _DecodedSheet extends StatefulWidget {
  const _DecodedSheet(this.value, this.policy);

  final DecodedValue value;
  final RedactionPolicy? policy;

  @override
  State<_DecodedSheet> createState() => _DecodedSheetState();
}

class _DecodedSheetState extends State<_DecodedSheet> {
  late final _json = JsonController(widget.value.text, policy: widget.policy);

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.value.note;
    return Padding(
      // Search needs room for the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Open far enough for short values, and at most three quarters.
          final rows = _json.tree == null ? 6 : _json.lines.length;
          final content =
              MediaQuery.textScalerOf(context).scale(rows * 30 + 100) +
              floatingBarSpace(context);
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: (content / constraints.maxHeight).clamp(.45, .75),
            minChildSize: .25,
            maxChildSize: 1,
            builder: (context, scroll) => PrimaryScrollController(
              controller: scroll,
              child: Column(
                children: [
                  const _Handle(),
                  Expanded(
                    child: InspectorPage(
                      title: widget.value.title,
                      json: _json,
                      content: (_) => [
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (note != null)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    0,
                                    16,
                                    12,
                                  ),
                                  child: Text(
                                    note,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ),
                              if (_json.tree == null) PlainTextBody(_json.text),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Smaller than the standard one, as the title and the rows drag the sheet too.
class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 4,
    margin: const EdgeInsets.only(top: 10, bottom: 2),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.outline,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

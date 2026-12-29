import 'package:flutter/material.dart';

import '../design/inspector_style.dart';

const notJsonNote = 'Shown as text: not JSON, or too large to explore.';

/// Text that can't be shown as JSON lines.
class PlainTextBody extends StatelessWidget {
  const PlainTextBody(this.text, {this.note, super.key});

  final String text;

  /// Why it's shown as text.
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (note case final note?) ...[
          Text(
            note,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
        ],
        SelectableText(text, style: inspectorMono),
      ],
    ),
  );
}

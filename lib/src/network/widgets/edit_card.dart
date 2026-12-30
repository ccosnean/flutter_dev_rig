import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/inspector_style.dart';
import 'bar_parts.dart';
import 'row_selection.dart';

/// Holds the fields of a [PendingEdit] where the selected rows were.
class EditCard extends StatelessWidget {
  const EditCard({
    required this.edit,
    required this.title,
    required this.onApply,
    required this.onCancel,
    required this.children,
    super.key,
  });

  final PendingEdit edit;

  /// What is edited, such as a JSONPath.
  final String title;
  final VoidCallback onApply;
  final VoidCallback onCancel;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): onCancel,
        for (final control in [true, false])
          SingleActivator(
            LogicalKeyboardKey.enter,
            control: control,
            meta: !control,
          ): () {
            if (edit.canApply) onApply();
          },
      },
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          border: Border(left: BorderSide(width: 3, color: scheme.primary)),
        ),
        padding: const EdgeInsets.fromLTRB(13, 10, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: inspectorMono.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// A text field for JSON, headers and other text that is taken literally.
class CodeField extends StatelessWidget {
  const CodeField({
    required this.controller,
    this.focusNode,
    this.expands = false,
    this.keyboardType = TextInputType.multiline,
    this.inputFormatters,
    this.pinnedAbove = 0,
    this.hint,
    this.error,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;

  /// Whether it fills the space it has, rather than growing with its text.
  final bool expands;
  final TextInputType keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  /// The height of a bar that covers the top of the page.
  final double pinnedAbove;
  final String? hint;
  final String? error;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    autofocus: expands,
    minLines: expands ? null : 1,
    maxLines: null,
    expands: expands,
    textAlignVertical: TextAlignVertical.top,
    keyboardType: keyboardType,
    inputFormatters: inputFormatters,
    // Keeps the cursor out from under the bars.
    scrollPadding: expands
        ? const EdgeInsets.all(20)
        : EdgeInsets.fromLTRB(
            20,
            pinnedAbove + 20,
            20,
            floatingBarSpace(context) + 20,
          ),
    autocorrect: false,
    enableSuggestions: false,
    // Curly quotes would break JSON.
    smartQuotesType: SmartQuotesType.disabled,
    smartDashesType: SmartDashesType.disabled,
    style: inspectorMono.copyWith(
      color: Theme.of(context).colorScheme.onSurface,
    ),
    decoration: InputDecoration(
      hintText: hint,
      errorText: error,
      errorMaxLines: 3,
    ),
  );
}

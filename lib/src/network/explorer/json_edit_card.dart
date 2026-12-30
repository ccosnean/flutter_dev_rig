import 'package:flutter/material.dart';

import '../widgets/choices.dart';
import '../widgets/edit_card.dart';
import 'json_edit.dart';

/// Edits a part of a JSON text where its lines were.
class JsonEditCard extends StatefulWidget {
  const JsonEditCard(
    this.edit, {
    required this.pinnedAbove,
    required this.onApply,
    required this.onCancel,
    super.key,
  });

  final JsonEdit edit;

  /// The height of a bar that covers the top of the page.
  final double pinnedAbove;
  final VoidCallback onApply;
  final VoidCallback onCancel;

  @override
  State<JsonEditCard> createState() => _JsonEditCardState();
}

class _JsonEditCardState extends State<JsonEditCard> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusField();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// The lines have the focus, so the field wouldn't get it by itself.
  void _focusField() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && widget.edit.valueType.hasField) _focus.requestFocus();
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.edit,
    builder: (context, _) {
      final JsonEditCard(:edit, :pinnedAbove, :onApply, :onCancel) = widget;
      final theme = Theme.of(context);
      final type = edit.valueType;
      return EditCard(
        edit: edit,
        title: edit.title,
        onApply: onApply,
        onCancel: onCancel,
        children: [
          if (edit.isTooLong)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Too long to edit here. Write what should replace it, or '
                'select a smaller part.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (edit.isValue) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final option in JsonEditType.values)
                  ChoiceButton(
                    option.label,
                    selected: option == type,
                    padding: 10,
                    onTap: () {
                      edit.valueType = option;
                      _focusField();
                    },
                  ),
              ],
            ),
            if (type.hasField) const SizedBox(height: 10),
          ],
          if (type.hasField)
            CodeField(
              // Another keyboard needs a new field.
              key: ValueKey(type),
              controller: edit.field,
              focusNode: _focus,
              pinnedAbove: pinnedAbove,
              keyboardType: type == JsonEditType.number
                  ? const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    )
                  : TextInputType.multiline,
              inputFormatters: [if (type == JsonEditType.raw) jsonIndentation],
              hint: type == JsonEditType.raw
                  ? 'Type or paste JSON'
                  : 'Empty text',
              error: edit.error,
            ),
        ],
      );
    },
  );
}

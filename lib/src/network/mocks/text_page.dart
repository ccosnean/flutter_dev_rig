import 'package:flutter/material.dart';

import '../widgets/edit_card.dart';

/// Edits a whole body or all headers on a page of its own. Returns null if it
/// was left without applying the changes.
Future<String?> editText(
  BuildContext context, {
  required String title,
  required TextEditingController Function() controller,
  required String hint,
  String? Function(String text)? check,
}) => Navigator.of(context).push(
  MaterialPageRoute<String>(
    builder: (_) => _TextPage(title, controller, hint, check),
  ),
);

class _TextPage extends StatefulWidget {
  const _TextPage(this.title, this.controller, this.hint, this.check);

  final String title;

  /// Creates the controller, which the page disposes.
  final TextEditingController Function() controller;
  final String hint;

  /// Says why a text can't be applied.
  final String? Function(String text)? check;

  @override
  State<_TextPage> createState() => _TextPageState();
}

class _TextPageState extends State<_TextPage> {
  late final _text = widget.controller()
    ..selection = const TextSelection.collapsed(offset: 0);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _text,
    builder: (context, _) {
      final error = widget.check?.call(_text.text);
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            TextButton(
              onPressed: error == null
                  ? () => Navigator.of(context).pop(_text.text)
                  : null,
              child: const Text('Apply'),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: CodeField(
              key: const ValueKey('text'),
              controller: _text,
              expands: true,
              hint: widget.hint,
              error: error,
            ),
          ),
        ),
      );
    },
  );
}

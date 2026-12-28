import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> copyInspectorText(
  BuildContext context,
  String text, {
  String label = 'Copied',
}) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(label), duration: const Duration(seconds: 2)),
      );
    }
  } on Object {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Clipboard unavailable. Select the text to copy it.'),
        ),
      );
    }
  }
}

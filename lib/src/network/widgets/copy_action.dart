import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Returns false when the platform refuses, such as a browser without focus.
Future<bool> writeClipboard(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } on Object {
    return false;
  }
}

Future<void> copyInspectorText(
  BuildContext context,
  String text, {
  String label = 'Copied',
}) async {
  final copied = await writeClipboard(text);
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    copied
        ? SnackBar(content: Text(label), duration: const Duration(seconds: 2))
        : const SnackBar(
            content: Text('Clipboard unavailable. Select the text to copy it.'),
          ),
  );
}

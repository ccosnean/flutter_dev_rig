import 'package:app_network_core/app_network_core.dart';
import 'package:flutter/material.dart';

import '../design/inspector_theme.dart';
import '../widgets/copy_action.dart';

Future<void> showJwtInspector(BuildContext context, String token) async {
  JwtPreview? preview;
  String? error;
  try {
    preview = decodeJwtPreview(token);
  } on FormatException catch (exception) {
    error = exception.message;
  }
  final decoded = preview;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        decoded?.encrypted == true ? 'Encrypted token · JWE' : 'JWT decoded',
      ),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (error != null) Text(error),
              if (decoded != null) ...[
                Text(
                  decoded.encrypted
                      ? 'Header decoded. The claims are encrypted and require a decryption key.'
                      : 'Decoded locally · signature not verified',
                ),
                const SizedBox(height: 18),
                _Section(title: 'Header', text: decoded.headerJson),
                if (decoded.claimsJson != null)
                  _Section(title: 'Claims', text: decoded.claimsJson!),
                for (final time in decoded.times.entries) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    '${time.key}: ${time.value.toIso8601String()}\nLocal: ${time.value.toLocal()}${time.key == 'exp' ? (DateTime.now().toUtc().isBefore(time.value) ? '\nExpiration is in the future (unverified).' : '\nExpiration has passed (unverified).') : ''}',
                    style: inspectorMono,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.text});
  final String title;
  final String text;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          IconButton(
            tooltip: 'Copy JWT $title',
            onPressed: () => copyInspectorText(context, text),
            icon: const Icon(Icons.copy, size: 16),
          ),
        ],
      ),
      SelectableText(text, style: inspectorMono),
      const SizedBox(height: 12),
    ],
  );
}

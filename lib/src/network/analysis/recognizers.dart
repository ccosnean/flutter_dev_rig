import 'dart:convert';

import 'package:flutter_dev_rig/src/core/core.dart';

import 'jwt_preview.dart';

enum RecognizedKind { jwt, epoch, isoDate, url, uuid, base64 }

final class RecognizedValue {
  const RecognizedValue(this.kind, this.label, this.detail);
  final RecognizedKind kind;
  final String label;
  final String detail;
}

/// Conservative bounded recognition; token contents decode only on request.
RecognizedValue? recognizeValue(
  Object? value, {
  String key = '',
  RedactionPolicy? policy,
}) {
  final text = value is String
      ? value
      : value is num
      ? '$value'
      : '';
  if (text.isEmpty || text.length > 16384) return null;
  if (text == CaptureSanitizer.jwtMarker) {
    return const RecognizedValue(
      RecognizedKind.jwt,
      'JWT · redacted',
      'Compact token detected. Claims are not retained. Decoding would not verify its signature.',
    );
  }
  if (looksLikeJwt(text)) {
    return const RecognizedValue(
      RecognizedKind.jwt,
      'JWT · decode',
      'Inspect the token header and claims locally. Signature not verified.',
    );
  }
  if (text.length > 8192) return null;
  if (RegExp(
        r'(time|date|timestamp|_at$|At$)',
        caseSensitive: false,
      ).hasMatch(key) &&
      RegExp(r'^\d{10}(\d{3})?$').hasMatch(text)) {
    final integer = int.parse(text);
    final milliseconds = text.length == 10 ? integer * 1000 : integer;
    final date = DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
    if (date.year >= 2000 && date.year <= 2100) {
      return RecognizedValue(
        RecognizedKind.epoch,
        'Unix ${text.length == 10 ? 'seconds' : 'milliseconds'}',
        '${date.toIso8601String()}\nLocal: ${date.toLocal()}',
      );
    }
  }
  if (RegExp(
    r'^\d{4}-\d{2}-\d{2}(T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(\.\d+)?(Z|[+-]([01]\d|2[0-3]):?[0-5]\d)?)?$',
  ).hasMatch(text)) {
    final parsed = DateTime.tryParse(text);
    final datePart = DateTime.tryParse(text.substring(0, 10));
    if (parsed != null &&
        datePart != null &&
        datePart.toIso8601String().startsWith(text.substring(0, 10))) {
      final zone =
          text.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(text);
      return RecognizedValue(
        RecognizedKind.isoDate,
        text.length == 10 ? 'ISO date' : 'ISO timestamp',
        text.length == 10
            ? '$text · date only, no timezone'
            : zone
            ? '${parsed.toUtc().toIso8601String()}\nLocal: ${parsed.toLocal()}'
            : '$text · timezone unspecified',
      );
    }
  }
  final uri = Uri.tryParse(text);
  if (uri != null &&
      uri.hasAuthority &&
      ['https', 'http'].contains(uri.scheme)) {
    return RecognizedValue(
      RecognizedKind.url,
      'URL',
      CaptureSanitizer(policy: policy).uri(uri).toString(),
    );
  }
  if (RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  ).hasMatch(text)) {
    return RecognizedValue(RecognizedKind.uuid, 'UUID', text);
  }
  if (text.length >= 16 &&
      text.length <= 4096 &&
      text.length % 4 == 0 &&
      (text.endsWith('=') ||
          RegExp('base64|encoded|blob', caseSensitive: false).hasMatch(key)) &&
      RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(text)) {
    try {
      base64.decode(text);
      return const RecognizedValue(
        RecognizedKind.base64,
        'Base64',
        'Decode a bounded text preview explicitly. Binary data is not displayed.',
      );
    } on FormatException {
      return null;
    }
  }
  return null;
}

String decodeBase64Preview(String value, {RedactionPolicy? policy}) {
  if (value.length > 4096) return 'Value exceeds the decode limit.';
  try {
    final decoded = utf8.decode(base64.decode(value));
    if (decoded.runes.any((c) => c < 32 && c != 9 && c != 10 && c != 13)) {
      return 'Binary content is not displayed.';
    }
    final safe = CaptureSanitizer(policy: policy);
    final body = safe.body(decoded);
    return body.text ?? body.unavailableReason!;
  } on FormatException {
    return 'Not valid Base64 UTF-8 text.';
  }
}

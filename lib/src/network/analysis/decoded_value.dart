import 'dart:convert';

import 'package:flutter_dev_rig/src/core/core.dart';

import 'jwt_preview.dart';

/// What a value contains once it's decoded.
final class DecodedValue {
  const DecodedValue(this.title, this.text, {this.note});

  DecodedValue.json(String title, Object? json, {String? note})
    : this(title, jsonEncode(json), note: note);

  final String title;

  /// JSON or plain text.
  final String text;

  /// What else there is to know, such as an unverified signature.
  final String? note;
}

/// The header and claims of a JWT, or why it can't be decoded.
DecodedValue decodeJwt(String token) {
  final JwtPreview jwt;
  try {
    jwt = decodeJwtPreview(token);
  } on FormatException catch (error) {
    return DecodedValue('JWT', error.message);
  }
  final header = jsonDecode(jwt.headerJson);
  if (jwt.encrypted) {
    return DecodedValue.json('Encrypted JWT', {
      'header': header,
    }, note: 'The claims are encrypted and need a key to read.');
  }
  return DecodedValue.json(
    'JWT',
    {'header': header, 'claims': jsonDecode(jwt.claimsJson!)},
    note: [
      if (jwt.times['exp'] case final expires?) _expiry(expires),
      'Decoded on this device. The signature is not verified.',
    ].join('\n'),
  );
}

String _expiry(DateTime expires) {
  final left = expires.difference(DateTime.now());
  return left.isNegative
      ? 'Expired ${durationText(-left)} ago.'
      : 'Expires in ${durationText(left)}.';
}

/// Such as `1 h 30 min`: the two largest units that aren't zero.
String durationText(Duration duration) {
  final seconds = duration.inSeconds;
  final days = seconds ~/ 86400;
  final parts = [
    if (days > 0) days == 1 ? '1 day' : '$days days',
    if (seconds ~/ 3600 % 24 case final hours when hours > 0) '$hours h',
    if (seconds ~/ 60 % 60 case final minutes when minutes > 0) '$minutes min',
    if (seconds % 60 case final rest when rest > 0) '$rest s',
  ];
  return parts.isEmpty ? '0 s' : parts.take(2).join(' ');
}

/// Accepts both Base64 alphabets, with or without padding.
List<int>? base64Bytes(String text) {
  try {
    return base64.decode(
      base64.normalize(text.replaceAll('-', '+').replaceAll('_', '/')),
    );
  } on FormatException {
    return null;
  }
}

/// The text in [bytes], or null when they are binary.
String? printableText(List<int> bytes) {
  try {
    final text = utf8.decode(bytes);
    final isText = !text.runes.any(
      (rune) =>
          rune < 32 && rune != 9 && rune != 10 && rune != 13 || rune == 127,
    );
    return isText ? text : null;
  } on FormatException {
    return null;
  }
}

/// Text goes through [policy], as it was hidden from it when captured.
DecodedValue decodeBytes(List<int> bytes, {RedactionPolicy? policy}) {
  final text = printableText(bytes);
  if (text != null) {
    final body = CaptureSanitizer(policy: policy).body(text);
    return DecodedValue('Decoded Base64', body.text ?? body.unavailableReason!);
  }
  const shown = 64;
  return DecodedValue.json('Binary data', {
    'type': _fileType(bytes) ?? 'Unknown',
    'bytes': bytes.length,
    if (policy?.enabled == false)
      'hex':
          '${hexText(bytes.take(shown), separator: ' ')}'
          '${bytes.length > shown ? ' …' : ''}',
  });
}

String hexText(Iterable<int> bytes, {String separator = ''}) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(separator);

String? _fileType(List<int> bytes) {
  bool has(List<int> magic, [int at = 0]) =>
      bytes.length >= at + magic.length &&
      Iterable<int>.generate(magic.length)
          .every((index) => bytes[at + index] == magic[index]);
  return has([0x89, 0x50, 0x4e, 0x47])
      ? 'PNG image'
      : has([0xff, 0xd8, 0xff])
      ? 'JPEG image'
      : has('GIF8'.codeUnits)
      ? 'GIF image'
      : has('RIFF'.codeUnits) && has('WEBP'.codeUnits, 8)
      ? 'WebP image'
      : has('%PDF'.codeUnits)
      ? 'PDF document'
      : has([0x1f, 0x8b])
      ? 'gzip'
      : has([0x50, 0x4b, 0x03, 0x04])
      ? 'ZIP archive'
      : null;
}

/// Null when [text] isn't valid percent-encoding.
String? percentDecoded(String text, {bool plusIsSpace = false}) {
  if (RegExp(r'[^\x00-\x7f]|%(?![0-9A-Fa-f]{2})').hasMatch(text)) return null;
  try {
    return plusIsSpace
        ? Uri.decodeQueryComponent(text)
        : Uri.decodeComponent(text);
  } on FormatException {
    return null;
  }
}

/// Repeated names get a list of their values.
Map<String, Object> decodeQuery(String query) {
  String decode(String text) => percentDecoded(text, plusIsSpace: true) ?? text;
  final values = <String, List<String>>{};
  for (final pair in query.split('&')) {
    if (pair.isEmpty) continue;
    final at = pair.indexOf('=');
    (values[decode(at < 0 ? pair : pair.substring(0, at))] ??= []).add(
      at < 0 ? '' : decode(pair.substring(at + 1)),
    );
  }
  return values.map(
    (name, values) =>
        MapEntry(name, values.length == 1 ? values.single : values),
  );
}

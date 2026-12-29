import 'dart:convert';

import 'package:flutter_dev_rig/src/core/core.dart';

import 'decoded_value.dart';
import 'header_decoders.dart';
import 'jwt_preview.dart';

enum RecognizedKind {
  jwt,

  /// `Basic` user name and password.
  credentials,

  /// A header with a syntax of its own, such as cookies or a digest.
  header,
  epoch,
  isoDate,
  httpDate,

  /// A number of seconds.
  duration,

  /// A number of bytes.
  size,
  url,
  uuid,
  base64,

  /// JSON inside a string.
  json,

  /// Percent-encoded text, or a query string.
  encoded,
}

final class RecognizedValue {
  const RecognizedValue(
    this.kind,
    this.label,
    this.detail, {
    this.action = 'Decode',
    this.decode,
  });

  final RecognizedKind kind;
  final String label;
  final String detail;

  /// What [decode] does, in a word or two.
  final String action;

  /// Null when there is nothing more to see.
  final DecodedValue Function()? decode;

  /// A reading that fits next to the value, such as a date in local time.
  String? get reading => switch (kind) {
    RecognizedKind.epoch ||
    RecognizedKind.isoDate ||
    RecognizedKind.httpDate ||
    RecognizedKind.duration ||
    RecognizedKind.size => detail,
    _ => null,
  };
}

/// Recognizes a header or query parameter. One name can have several values.
RecognizedValue? recognizeHeader(
  String name,
  List<String> values, {
  RedactionPolicy? policy,
}) {
  final key = name.toLowerCase();
  if (values.length == 1) {
    final text = values.single;
    return switch (key) {
      'age' => _duration(text),
      'content-length' => _size(text),
      _ => recognizeValue(text, key: key, policy: policy),
    };
  }
  if (_named(key, values) case final recognized?) return recognized;
  final hasMore = values.any((text) {
    final value = recognizeValue(text, key: key, policy: policy);
    return value?.reading != null || value?.decode != null;
  });
  return hasMore
      ? RecognizedValue(
          RecognizedKind.header,
          '${values.length} values',
          'Each value can be decoded on its own.',
          decode: () => DecodedValue.json(name, values),
        )
      : null;
}

/// Conservative bounded recognition; token contents decode only on request.
///
/// [key] is the name the value goes by. Some values only have a meaning together
/// with it.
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
    const about =
        'Compact token detected. Claims are not retained. Decoding would not verify its signature.';
    return RecognizedValue(
      RecognizedKind.jwt,
      'JWT · redacted',
      about,
      action: 'About token',
      decode: () => const DecodedValue('Redacted JWT', about),
    );
  }
  if (_jwt(text) case final jwt?) return jwt;
  final name = key.toLowerCase().replaceAll('_', '-');
  if (_named(name, [text]) case final header?) return header;
  // Credentials are redacted on capture. This is for text that never was.
  if (policy?.enabled == false) {
    if (decodeBasic(text) case final credentials?) {
      return RecognizedValue(
        RecognizedKind.credentials,
        'Basic credentials',
        'User name and password.',
        decode: () => credentials,
      );
    }
  }
  return _date(text, key) ??
      _seconds(text, name) ??
      _url(text, policy) ??
      _uuid(text) ??
      _json(text) ??
      _base64(text, key, policy) ??
      _encoded(text);
}

RecognizedValue? _jwt(String text) {
  // Usually a Bearer token, but DPoP and others work the same way.
  final token =
      RegExp(r'^[A-Za-z][\w-]*\s+(eyJ\S+)$').firstMatch(text)?[1] ?? text;
  return looksLikeJwt(token)
      ? RecognizedValue(
          RecognizedKind.jwt,
          'JWT · decode',
          'Inspect the token header and claims locally. Signature not verified.',
          action: 'Decode JWT',
          decode: () => decodeJwt(token),
        )
      : null;
}

RecognizedValue? _named(String name, List<String> values) {
  final decoded = decodeNamed(name, values);
  return decoded == null
      ? null
      : RecognizedValue(
          RecognizedKind.header,
          decoded.title,
          'A header with several parts.',
          decode: () => decoded,
        );
}

// Dates and amounts

String _moment(DateTime date) =>
    '${date.toUtc().toIso8601String()}\nLocal: ${date.toLocal()}';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

RecognizedValue? _date(String text, String key) {
  // The longest is an HTTP date with a named zone.
  if (text.length < 10 || text.length > 40) return null;
  if (RegExp(
        r'(time|date|timestamp|_at$|At$|expir|reset$|^(exp|iat|nbf)$)',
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
        _moment(date),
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
            ? _moment(parsed)
            : '$text · timezone unspecified',
      );
    }
  }
  // The form in signed AWS requests: 20261024T074300Z.
  if (RegExp(
    r'^20\d{2}(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])T([01]\d|2[0-3])[0-5]\d[0-5]\dZ$',
  ).hasMatch(text)) {
    return RecognizedValue(
      RecognizedKind.isoDate,
      'ISO timestamp',
      _moment(DateTime.parse(text)),
    );
  }
  // Cookies may have dashes in it: Sat, 24-Oct-2026 07:43:00 GMT.
  final http = RegExp(
    r'^[A-Z][a-z]{2,8}, (\d{2})[ -]([A-Z][a-z]{2})[ -](\d{4}) '
    r'([01]\d|2[0-3]):([0-5]\d):([0-5]\d) GMT$',
  ).firstMatch(text);
  if (http != null && _months.contains(http[2])) {
    return RecognizedValue(
      RecognizedKind.httpDate,
      'HTTP date',
      _moment(
        DateTime.utc(
          int.parse(http[3]!),
          _months.indexOf(http[2]!) + 1,
          int.parse(http[1]!),
          int.parse(http[4]!),
          int.parse(http[5]!),
          int.parse(http[6]!),
        ),
      ),
    );
  }
  return null;
}

RecognizedValue? _seconds(String text, String name) {
  if (RegExp(r'(^|-)max-?age$|^retry-after$|expires-?in$|^x-amz-expires$')
      .hasMatch(name)) {
    return _duration(text);
  }
  if (!const {
    'cache-control',
    'strict-transport-security',
    'alt-svc',
  }.contains(name)) {
    return null;
  }
  final parts = {
    for (final match in RegExp(
      r'\b(max-age|s-maxage|stale-while-revalidate|stale-if-error|ma)="?(\d{2,10})\b',
    ).allMatches(text))
      if (int.parse(match[2]!) case final seconds when seconds >= 60)
        '${match[1]} is ${durationText(Duration(seconds: seconds))}',
  };
  return parts.isEmpty
      ? null
      : RecognizedValue(RecognizedKind.duration, 'Lifetime', parts.join('\n'));
}

/// Null for less than a minute, which is clear as it is.
RecognizedValue? _duration(String text) {
  if (!RegExp(r'^\d{2,10}$').hasMatch(text)) return null;
  final seconds = int.parse(text);
  return seconds < 60
      ? null
      : RecognizedValue(
          RecognizedKind.duration,
          'Seconds',
          '$text seconds is ${durationText(Duration(seconds: seconds))}',
        );
}

RecognizedValue? _size(String text) {
  if (!RegExp(r'^\d{4,15}$').hasMatch(text)) return null;
  var size = int.parse(text) / 1024;
  if (size < 1) return null;
  var unit = 0;
  while (size >= 1024 && unit < 2) {
    size /= 1024;
    unit++;
  }
  return RecognizedValue(
    RecognizedKind.size,
    'Bytes',
    '$text bytes is ${size.toStringAsFixed(1)} ${const ['KiB', 'MiB', 'GiB'][unit]}',
  );
}

// Text in text

RecognizedValue? _url(String text, RedactionPolicy? policy) {
  if (text.length > 8192) return null;
  if (text.startsWith('data:')) return _dataUrl(text, policy);
  // A redirect may leave out the host. App links have a scheme of their own.
  final relative = RegExp(r'^/\S*\?[^\s=]+=').hasMatch(text);
  if (!relative && !RegExp(r'^[a-z][a-z0-9+.-]*://\S+$').hasMatch(text)) {
    return null;
  }
  final uri = Uri.tryParse(text);
  if (uri == null || !relative && !uri.hasAuthority) return null;
  final safe = CaptureSanitizer(policy: policy).uri(uri);
  final hasMore = safe.hasQuery || safe.hasFragment || safe.path.contains('%');
  return RecognizedValue(
    RecognizedKind.url,
    'URL',
    safe.toString(),
    decode: hasMore ? () => _decodeUrl(safe) : null,
  );
}

DecodedValue _decodeUrl(Uri uri) => DecodedValue.json('URL', {
  if (uri.hasScheme) 'scheme': uri.scheme,
  if (uri.hasAuthority) 'host': uri.authority,
  'path': percentDecoded(uri.path) ?? uri.path,
  if (uri.hasQuery) 'query': decodeQuery(uri.query),
  if (uri.hasFragment)
    'fragment': uri.fragment.contains('=')
        ? decodeQuery(uri.fragment)
        : percentDecoded(uri.fragment) ?? uri.fragment,
});

RecognizedValue? _dataUrl(String text, RedactionPolicy? policy) {
  final match = RegExp(
    r'^data:([\w.+/-]*)(?:;[\w=-]+)*?;base64,([A-Za-z0-9+/_-]+={0,2})$',
  ).firstMatch(text);
  final bytes = match == null ? null : base64Bytes(match[2]!);
  return bytes == null
      ? null
      : RecognizedValue(
          RecognizedKind.base64,
          'Data URL',
          'Decode its content.',
          decode: () => decodeBytes(bytes, policy: policy),
        );
}

RecognizedValue? _uuid(String text) =>
    RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      caseSensitive: false,
    ).hasMatch(text)
    ? RecognizedValue(RecognizedKind.uuid, 'UUID', text)
    : null;

RecognizedValue? _json(String text) => _isJson(text)
    ? RecognizedValue(
        RecognizedKind.json,
        'JSON',
        'JSON inside a string.',
        decode: () => DecodedValue('JSON', text),
      )
    : null;

/// Whether [text] is an object or array with something in it.
bool _isJson(String text) {
  final trimmed = text.trim();
  if (!(trimmed.startsWith('{') && trimmed.endsWith('}')) &&
      !(trimmed.startsWith('[') && trimmed.endsWith(']'))) {
    return false;
  }
  try {
    return switch (jsonDecode(trimmed)) {
      final Map<String, Object?> map => map.isNotEmpty,
      final List<Object?> list => list.isNotEmpty,
      _ => false,
    };
  } on FormatException {
    return false;
  }
}

RecognizedValue? _base64(String text, String key, RedactionPolicy? policy) {
  if (text.length < 8 || text.length > 4096) return null;
  if (!RegExp(r'^([A-Za-z0-9+/]+|[A-Za-z0-9_-]+)={0,2}$').hasMatch(text)) {
    return null;
  }
  // Ordinary words are valid Base64 too, so there has to be another sign of it:
  // the start of encoded JSON, padding, or the name.
  final startsAsJson = RegExp('^(eyJ|W3s|WyJ)').hasMatch(text);
  final isNamed = RegExp(
    r'base64|b64|encoded|blob|-bin$',
    caseSensitive: false,
  ).hasMatch(key);
  final isLikely = text.length >= 16 && (text.endsWith('=') || isNamed);
  if (!startsAsJson && !isLikely) return null;
  final bytes = base64Bytes(text);
  if (bytes == null) return null;
  final plain = printableText(bytes);
  if (!(plain != null && _isJson(plain))) {
    if (!isLikely) return null;
    // Without padding only readable text makes it certain.
    if (text.length % 4 != 0 && plain == null) return null;
  }
  return RecognizedValue(
    RecognizedKind.base64,
    'Base64',
    'Decode a bounded preview explicitly.',
    decode: () => decodeBytes(bytes, policy: policy),
  );
}

RecognizedValue? _encoded(String text) {
  if (text.length > 8192 || text.contains(RegExp(r'\s'))) return null;
  final DecodedValue decoded;
  if (RegExp(r'^[\w.%+\[\]-]+=[^&=]*(&[\w.%+\[\]-]+=[^&=]*)+$')
      .hasMatch(text)) {
    decoded = DecodedValue.json('Query string', decodeQuery(text));
  } else if (text.contains('%')) {
    final plain = percentDecoded(text);
    if (plain == null || plain == text) return null;
    decoded = DecodedValue('Decoded text', plain);
  } else {
    return null;
  }
  return RecognizedValue(
    RecognizedKind.encoded,
    decoded.title,
    'Decode the escaped characters.',
    decode: () => decoded,
  );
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

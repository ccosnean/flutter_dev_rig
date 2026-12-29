import 'dart:convert';

import 'decoded_value.dart';

/// Decodes values that have a syntax of their own, such as cookies.
///
/// [name] is lower case. Null when the syntax isn't known, or isn't followed.
DecodedValue? decodeNamed(String name, List<String> values) {
  final text = values.join(', ');
  final (title, json) = switch (name) {
    'cookie' => ('Cookies', _cookies(values.join('; '))),
    'set-cookie' => ('Cookies', _setCookies(values)),
    'authorization' ||
    'proxy-authorization' => ('Credentials', _aws(text) ?? _challenges(text)),
    'www-authenticate' ||
    'proxy-authenticate' => ('Challenge', _challenges(text)),
    'x-amz-credential' => ('AWS credential', _awsCredential(text)),
    'traceparent' => ('Trace', _traceParent(text)),
    'x-amzn-trace-id' => ('Trace', _awsTrace(text)),
    'baggage' => ('Baggage', _baggage(text)),
    'link' => ('Links', _links(text)),
    'content-disposition' => ('Content disposition', _disposition(text)),
    'server-timing' => ('Server timing', _serverTiming(text)),
    'content-security-policy' || 'content-security-policy-report-only' => (
      'Security policy',
      _securityPolicy(text),
    ),
    'content-md5' => ('Digest', _digests('md5=$text')),
    'digest' ||
    'content-digest' ||
    'repr-digest' ||
    'x-goog-hash' => ('Digest', _digests(text)),
    _ => ('', null),
  };
  return json == null ? null : DecodedValue.json(title, json);
}

/// `Basic` credentials.
DecodedValue? decodeBasic(String text) {
  final match = RegExp(
    r'^Basic\s+([A-Za-z0-9+/_-]+={0,2})$',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  final bytes = base64Bytes(match[1]!);
  if (bytes == null) return null;
  // Older servers and clients use Latin-1.
  final decoded = printableText(bytes) ?? latin1.decode(bytes);
  final colon = decoded.indexOf(':');
  if (colon < 0) return null;
  return DecodedValue.json('Basic credentials', {
    'username': decoded.substring(0, colon),
    'password': decoded.substring(colon + 1),
  }, note: 'Only encoded, not encrypted.');
}

const _quoted = r'"(?:[^"\\]|\\.)*"';
final _parameter = RegExp('([\\w*!-]+)\\s*=\\s*($_quoted|[^\\s,;]*)');

String _unquote(String text) =>
    text.length > 1 && text.startsWith('"') && text.endsWith('"')
    ? text
          .substring(1, text.length - 1)
          .replaceAllMapped(RegExp(r'\\(.)'), (match) => match[1]!)
    : text;

Map<String, String> _parameters(String text) => {
  for (final match in _parameter.allMatches(text))
    match[1]!: _unquote(match[2]!),
};

/// Splits at [separator], except inside quotes.
List<String> _split(String text, String separator) => [
  for (final match in RegExp('(?:$_quoted|[^"$separator])+').allMatches(text))
    if (match[0]!.trim() case final part when part.isNotEmpty) part,
];

/// `name=value`, or null without a name.
(String, String)? _pair(String text) {
  final at = text.indexOf('=');
  return at < 1
      ? null
      : (text.substring(0, at).trim(), text.substring(at + 1).trim());
}

String _cookieValue(String text) {
  final value = _unquote(text);
  return percentDecoded(value) ?? value;
}

Object? _cookies(String text) {
  final result = <String, Object>{};
  for (final part in text.split(';')) {
    if (part.trim().isEmpty) continue;
    final pair = _pair(part);
    if (pair == null) return null;
    final (name, value) = pair;
    final decoded = _cookieValue(value);
    // The same name can be set for several paths.
    result[name] = switch (result[name]) {
      null => decoded,
      final List<Object?> values => [...values, decoded],
      final first => [first, decoded],
    };
  }
  return result.isEmpty ? null : result;
}

Object? _setCookies(List<String> values) {
  final cookies = <Map<String, Object>>[];
  for (final value in values) {
    final parts = value.split(';');
    final pair = _pair(parts.first);
    if (pair == null) return null;
    cookies.add({
      'name': pair.$1,
      'value': _cookieValue(pair.$2),
      for (final part in parts.skip(1))
        if (_pair(part) case (final name, final value)?)
          name: name.toLowerCase() == 'max-age'
              ? int.tryParse(value) ?? value
              : value
        else if (part.trim().isNotEmpty)
          part.trim(): true,
    });
  }
  return cookies.length == 1 ? cookies.single : cookies;
}

/// Schemes with parameters, such as `Bearer error="invalid_token"`.
Object? _challenges(String text) {
  // A scheme followed by a token has none.
  if (RegExp(r'^\S+\s+[\w.~+/-]+=*$').hasMatch(text)) return null;
  final result = <Map<String, String>>[];
  var hasParameters = false;
  // A word is a parameter when an equals sign follows, and else a new scheme.
  for (final match in RegExp(
    '([A-Za-z][\\w*-]*)(?:\\s*(=)\\s*($_quoted|[^\\s,]*))?',
  ).allMatches(text)) {
    if (match[2] == null) {
      result.add({'scheme': match[1]!});
    } else {
      if (result.isEmpty) return null;
      hasParameters = true;
      final value = _unquote(match[3]!);
      result.last[match[1]!] = percentDecoded(value) ?? value;
    }
  }
  if (!hasParameters) return null;
  return result.length == 1 ? result.single : result;
}

Object? _aws(String text) {
  if (!text.startsWith('AWS4-')) return null;
  final values = {
    for (final match in RegExp(r'(\w+)=([^,\s]+)').allMatches(text))
      match[1]!: match[2]!,
  };
  final credential = _awsCredential(values['Credential'] ?? '');
  if (credential == null) return null;
  return {
    'algorithm': text.split(' ').first,
    ...credential,
    'signed_headers': ?values['SignedHeaders']?.split(';'),
    'signature': ?values['Signature'],
  };
}

Map<String, String>? _awsCredential(String text) {
  final parts = text.split('/');
  if (parts.length != 5 || !RegExp(r'^\d{8}$').hasMatch(parts[1])) return null;
  final day = parts[1];
  return {
    'access_key_id': parts[0],
    'date': '${day.substring(0, 4)}-${day.substring(4, 6)}-${day.substring(6)}',
    'region': parts[2],
    'service': parts[3],
  };
}

Object? _traceParent(String text) {
  final match = RegExp(
    r'^([0-9a-f]{2})-([0-9a-f]{32})-([0-9a-f]{16})-([0-9a-f]{2})$',
  ).firstMatch(text);
  return match == null
      ? null
      : {
          'version': match[1],
          'trace_id': match[2],
          'parent_id': match[3],
          'sampled': int.parse(match[4]!, radix: 16).isOdd,
        };
}

Object? _awsTrace(String text) {
  final root = RegExp(r'Root=1-([0-9a-f]{8})-[0-9a-f]{24}').firstMatch(text);
  if (root == null) return null;
  return {
    ..._parameters(text),
    'started_at': DateTime.fromMillisecondsSinceEpoch(
      int.parse(root[1]!, radix: 16) * 1000,
      isUtc: true,
    ).toIso8601String(),
  };
}

Object? _baggage(String text) {
  final result = <String, String>{};
  for (final member in text.split(',')) {
    // Properties after a semicolon are rarely used and have no set meaning.
    final pair = _pair(member.split(';').first);
    if (pair == null) return null;
    result[pair.$1] = percentDecoded(pair.$2) ?? pair.$2;
  }
  return result;
}

Object? _links(String text) {
  final links = [
    for (final match in RegExp(
      '<([^<>\\s]+)>((?:\\s*;\\s*[\\w*-]+\\s*=\\s*(?:$_quoted|[^\\s,;"]+))*)',
    ).allMatches(text))
      if (match[1] != 'REDACTED') {'url': match[1]!, ..._parameters(match[2]!)},
  ];
  return links.isEmpty ? null : links;
}

Object? _disposition(String text) {
  final parts = _split(text, ';');
  if (parts.length < 2) return null;
  final values = _parameters(parts.skip(1).join(';'));
  // The name with a star is the full one; the other is for old clients.
  final encoded = values.remove('filename*')?.split("''");
  if (encoded case [_, final name]) {
    values['filename'] = percentDecoded(name) ?? name;
  }
  return values.isEmpty ? null : {'type': parts.first, ...values};
}

Object? _serverTiming(String text) {
  final metrics = [
    for (final metric in _split(text, ','))
      {
        'name': metric.split(';').first.trim(),
        for (final MapEntry(:key, :value) in _parameters(metric).entries)
          key: num.tryParse(value) ?? value,
      },
  ];
  // Without a value there is nothing more to read.
  return metrics.any((metric) => metric.length > 1) ? metrics : null;
}

Object? _securityPolicy(String text) {
  final directives = {
    for (final directive in text.split(';'))
      if (directive.trim().split(RegExp(r'\s+'))
          case [final name, ...final sources] when name.isNotEmpty)
        name: sources.isEmpty ? true : sources,
  };
  return directives.isEmpty ? null : directives;
}

/// Servers send digests as Base64, while tools print them as hex.
Object? _digests(String text) {
  final result = <String, String>{};
  for (final part in text.split(',')) {
    final pair = _pair(part);
    if (pair == null) return null;
    final value = pair.$2.replaceAll(RegExp(r'^:|:$'), '');
    final bytes = value.isEmpty ? null : base64Bytes(value);
    if (bytes == null) return null;
    result[pair.$1] = hexText(bytes);
  }
  return result;
}

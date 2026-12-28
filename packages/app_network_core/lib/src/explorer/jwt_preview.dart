import 'dart:convert';

import 'json_tree.dart';

/// A local decode only. No signature verification, key lookup or network I/O.
final class JwtPreview {
  const JwtPreview({
    required this.headerJson,
    this.claimsJson,
    required this.encrypted,
    required this.times,
  });
  final String headerJson;
  final String? claimsJson;
  final bool encrypted;
  final Map<String, DateTime> times;
}

String _token(String value) =>
    value.trim().replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '');

bool looksLikeJwt(String value) {
  if (value.length > 16384) return false;
  return RegExp(
    r'^eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*\.[A-Za-z0-9_-]*(?:\.[A-Za-z0-9_-]*\.[A-Za-z0-9_-]*)?$',
  ).hasMatch(_token(value));
}

/// Decodes compact JWS header/claims or only a compact JWE protected header.
/// Throws [FormatException] for malformed, oversized or non-JSON content.
JwtPreview decodeJwtPreview(String value) {
  if (value.length > 16384) {
    throw const FormatException('Token exceeds the 16 KiB decode limit.');
  }
  final parts = _token(value).split('.');
  if ((parts.length != 3 && parts.length != 5) ||
      parts.any((part) => !RegExp(r'^[A-Za-z0-9_-]*$').hasMatch(part))) {
    throw const FormatException(
      'Expected a compact JWT with 3 or 5 Base64URL segments.',
    );
  }
  Map<String, Object?> decodeObject(String segment) {
    try {
      final decoded = utf8.decode(
        base64Url.decode(base64Url.normalize(segment)),
      );
      final tree = JsonTreeModel(decoded, maxNodes: 5000, maxDepth: 32);
      final object = tree.nodes.first.value;
      if (object is! Map<String, Object?>) throw const FormatException();
      return object;
    } on FormatException {
      throw const FormatException(
        'Token header or claims are not a supported JSON object.',
      );
    }
  }

  final header = decodeObject(parts[0]);
  final encrypted = parts.length == 5;
  if (header['alg'] is! String || (encrypted && header['enc'] is! String)) {
    throw const FormatException(
      'Token header is missing its algorithm fields.',
    );
  }
  if (header['b64'] == false) {
    throw const FormatException(
      'Unencoded JWS payloads are not supported by this JWT decoder.',
    );
  }
  final claims = encrypted ? null : decodeObject(parts[1]);
  final times = <String, DateTime>{};
  for (final name in ['iat', 'nbf', 'exp']) {
    final number = claims?[name];
    if (number is num && number.isFinite && number.abs() <= 8640000000000) {
      times[name] = DateTime.fromMillisecondsSinceEpoch(
        (number * 1000).round(),
        isUtc: true,
      );
    }
  }
  const encoder = JsonEncoder.withIndent('  ');
  return JwtPreview(
    headerJson: encoder.convert(header),
    claimsJson: claims == null ? null : encoder.convert(claims),
    encrypted: encrypted,
    times: Map.unmodifiable(times),
  );
}

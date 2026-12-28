import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import '../model/body_preview.dart';
import '../model/snapshots.dart';

/// Capture policy. Defaults redact credentials; [RedactionPolicy.none] retains
/// visible content for local inspection while keeping resource limits.
final class RedactionPolicy {
  RedactionPolicy({
    Iterable<String> additionalSensitiveKeys = const [],
    Iterable<RegExp> sensitiveKeyPatterns = const [],
    this.allowUnstructuredText = false,
  }) : enabled = true,
       additionalSensitiveKeys = Set.unmodifiable(
         additionalSensitiveKeys.map(normalizeKey),
       ),
       sensitiveKeyPatterns = List.unmodifiable(sensitiveKeyPatterns);

  const RedactionPolicy.none()
    : enabled = false,
      allowUnstructuredText = true,
      additionalSensitiveKeys = const {},
      sensitiveKeyPatterns = const [];

  final bool enabled;

  final Set<String> additionalSensitiveKeys;
  final List<RegExp> sensitiveKeyPatterns;

  /// Explicit opt-in: arbitrary prose may contain secrets without recognizable
  /// keys. Pattern redaction cannot guarantee removal of those secrets.
  final bool allowUnstructuredText;

  static String normalizeKey(String key) =>
      key.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  static const _sensitive = {
    'authorization',
    'proxyauthorization',
    'cookie',
    'setcookie',
    'token',
    'accesstoken',
    'refreshtoken',
    'idtoken',
    'jwt',
    'password',
    'passwd',
    'secret',
    'clientsecret',
    'apikey',
    'xapikey',
    'key',
    'code',
    'sessionid',
    'sessiontoken',
    'csrftoken',
    'xcsrftoken',
    'signature',
    'xamzsignature',
    'xamzcredential',
    'xamzsecuritytoken',
    'xgoogsignature',
    'xgoogcredential',
    'sig',
    'credential',
    'privatekey',
    'accesskey',
  };

  bool isSensitive(String key) {
    if (!enabled) return false;
    final normalized = normalizeKey(key);
    return _sensitive.contains(normalized) ||
        additionalSensitiveKeys.contains(normalized) ||
        sensitiveKeyPatterns.any((pattern) => pattern.hasMatch(key));
  }
}

/// Bounded, framework-independent conversion into safe retained snapshots.
final class CaptureSanitizer {
  CaptureSanitizer({RedactionPolicy? policy, this.maxBodyBytes = 256 * 1024})
    : policy = policy ?? RedactionPolicy() {
    if (maxBodyBytes < 0 || maxBodyBytes > BodyPreview.hardLimitBytes) {
      throw ArgumentError('Preview budget must be between 0 and 1 MiB.');
    }
  }

  final RedactionPolicy policy;
  final int maxBodyBytes;
  static const redacted = '<REDACTED>';
  static const jwtMarker = '<REDACTED:JWT>';
  static final _jwt = RegExp(
    r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*(?:\.[A-Za-z0-9_-]*\.[A-Za-z0-9_-]*)?',
  );
  static final _credential = RegExp(
    r'\b(Bearer|Basic)\s+[^\s,;]+',
    caseSensitive: false,
  );
  static final _assignment = RegExp(
    r'''\b(password|passwd|secret|access[_-]?token|refresh[_-]?token|api[_-]?key|token|authorization)\s*[:=]\s*["']?[^\s,;"'}]+''',
    caseSensitive: false,
  );
  static final _url = RegExp(r'''https?://[^\s<>"']+''');

  /// Redacts recognizable secrets without decoding token claims.
  String text(String value, {bool inspectUrls = true}) {
    if (!policy.enabled) return value;
    if (value.length > 8192) return '<OMITTED: oversized value>';
    var safe = value
        .replaceAll(_jwt, jwtMarker)
        .replaceAllMapped(_credential, (match) => '${match[1]} $redacted')
        .replaceAllMapped(_assignment, (match) => '${match[1]}=$redacted');
    if (inspectUrls) {
      safe = safe.replaceAllMapped(_url, (match) {
        final parsed = Uri.tryParse(match[0]!);
        return parsed == null ? redacted : uri(parsed).toString();
      });
    }
    return safe;
  }

  Uri uri(Uri input) => _uri(input, 0);

  Uri _uri(Uri input, int depth) {
    if (input.toString().length > 8192) {
      return Uri.parse('https://redacted.invalid/oversized-url');
    }
    if (!policy.enabled) return input;
    final query = <String, List<String>>{};
    var count = 0;
    for (final entry in input.queryParametersAll.entries) {
      if (++count > 128) {
        query['omitted'] = ['Query entry limit reached'];
        break;
      }
      query[text(entry.key, inspectUrls: false)] = policy.isSensitive(entry.key)
          ? [redacted]
          : entry.value
                .take(64)
                .map(
                  (value) => text(value, inspectUrls: false).replaceAllMapped(
                    _url,
                    (match) {
                      if (depth >= 4) return redacted;
                      final nested = Uri.tryParse(match[0]!);
                      return nested == null
                          ? redacted
                          : _uri(nested, depth + 1).toString();
                    },
                  ),
                )
                .toList();
    }
    final segments = input.pathSegments;
    return Uri(
      scheme: input.scheme,
      host: input.host,
      port: input.hasPort ? input.port : null,
      pathSegments: [
        for (var i = 0; i < segments.length; i++)
          i > 0 && policy.isSensitive(segments[i - 1])
              ? redacted
              : text(segments[i], inspectUrls: false),
      ],
      queryParameters: query.isEmpty ? null : query,
    );
  }

  Map<String, List<String>> headers(Map<String, Object?> values) {
    final result = <String, List<String>>{};
    var budget = 32 * 1024;
    for (final entry in values.entries.take(128)) {
      final key = text(entry.key.toLowerCase());
      final items = entry.value is List
          ? entry.value as List<Object?>
          : [entry.value];
      final safe = policy.isSensitive(key)
          ? [redacted]
          : [
              for (final item in items.take(32))
                item is String
                    ? text(item)
                    : item is num || item is bool
                    ? '$item'
                    : '<unavailable>',
            ];
      budget -= key.length + safe.fold(0, (sum, item) => sum + item.length);
      if (budget < 0) {
        result['x-appnetwork-omitted'] = ['Header size limit'];
        break;
      }
      result.putIfAbsent(key, () => []).addAll(safe);
    }
    return result;
  }

  BodyPreview unavailable(
    BodyKind kind,
    String reason, {
    int? size,
    bool truncated = false,
  }) => BodyPreview(
    kind: kind,
    unavailableReason: reason,
    originalSizeBytes: size,
    isTruncated: truncated,
    isRedacted: policy.enabled,
  );

  /// Never consumes streams, invokes arbitrary toJson/toString, or decodes bytes.
  BodyPreview body(
    Object? value, {
    String? contentType,
    BodyKind? kind,
    int? size,
    bool structuredValue = false,
  }) {
    if (value is Stream) {
      return unavailable(
        BodyKind.unknown,
        'Streaming content is not consumed.',
        size: size,
      );
    }
    if (value is TypedData) {
      return unavailable(
        BodyKind.binary,
        'Binary content is not decoded.',
        size: value.lengthInBytes,
      );
    }
    var bodyKind = kind ?? (value is String ? BodyKind.text : BodyKind.json);
    Object? decoded = value;
    if (value is String && !structuredValue) {
      if (value.length > maxBodyBytes ||
          utf8.encode(value).length > maxBodyBytes) {
        return unavailable(
          bodyKind,
          'Body exceeds the preview byte limit.',
          size: size,
          truncated: true,
        );
      }
      final mime = contentType?.split(';').first.toLowerCase();
      try {
        if (mime == 'application/x-www-form-urlencoded' ||
            kind == BodyKind.form) {
          decoded = Uri.splitQueryString(value);
          bodyKind = BodyKind.form;
        } else {
          decoded = jsonDecode(value);
          bodyKind = BodyKind.json;
        }
      } on FormatException {
        if (!policy.allowUnstructuredText) {
          return unavailable(
            bodyKind,
            'Unstructured text omitted by the privacy policy.',
            size: size,
          );
        }
        final safe = text(value);
        return BodyPreview(
          kind: BodyKind.text,
          text: safe,
          originalSizeBytes: size,
          isRedacted: safe != value,
        ).limitedTo(maxBodyBytes);
      }
    }
    final walker = _SafeWalker(this);
    try {
      final safe = walker.walk(decoded, 0);
      final encoded = jsonEncode(safe);
      if (utf8.encode(encoded).length > maxBodyBytes) {
        throw const _PreviewLimit();
      }
      return BodyPreview(
        kind: bodyKind,
        text: encoded,
        originalSizeBytes: size,
        isRedacted: walker.changed,
      );
    } on _PreviewLimit {
      return unavailable(
        bodyKind,
        'Body exceeds the preview size, depth, or node limit.',
        size: size,
        truncated: true,
      );
    } on Object {
      return unavailable(
        bodyKind,
        'Body could not be safely inspected.',
        size: size,
      );
    }
  }

  BodyPreview? preview(BodyPreview? value) {
    if (value == null) return null;
    if (value.text == null) {
      return BodyPreview(
        kind: value.kind,
        originalSizeBytes: value.originalSizeBytes,
        unavailableReason: text(value.unavailableReason!),
        isRedacted: value.isRedacted,
        isTruncated: value.isTruncated,
      );
    }
    Object? content = value.text;
    if (value.kind == BodyKind.json ||
        value.kind == BodyKind.form ||
        value.kind == BodyKind.multipart) {
      try {
        content = jsonDecode(value.text!);
      } on FormatException {
        if (!policy.enabled) {
          return body(
            value.text!,
            kind: BodyKind.text,
            size: value.originalSizeBytes,
          );
        }
        return unavailable(
          value.kind,
          'Malformed structured content omitted by the privacy policy.',
        );
      }
    }
    final safe = body(
      content,
      kind: value.kind,
      size: value.originalSizeBytes,
      structuredValue:
          value.kind == BodyKind.json ||
          value.kind == BodyKind.form ||
          value.kind == BodyKind.multipart,
    );
    return BodyPreview(
      kind: safe.kind,
      text: safe.text,
      unavailableReason: safe.unavailableReason,
      originalSizeBytes: safe.originalSizeBytes,
      isRedacted: value.isRedacted || safe.isRedacted,
      isTruncated: value.isTruncated || safe.isTruncated,
    );
  }

  RequestSnapshot request(RequestSnapshot value) => RequestSnapshot(
    method: value.method,
    uri: uri(value.uri),
    headers: headers(value.headers),
    body: preview(value.body),
  );

  ResponseSnapshot response(ResponseSnapshot value) => ResponseSnapshot(
    statusCode: value.statusCode,
    statusMessage: policy.enabled ? null : value.statusMessage,
    headers: headers(value.headers),
    body: preview(value.body),
  );

  FailureSnapshot failure(FailureSnapshot value) => FailureSnapshot(
    category: value.category,
    message: !policy.enabled && value.message != null
        ? text(value.message!)
        : switch (value.category) {
            FailureCategory.response => 'HTTP response rejected by the client.',
            FailureCategory.connection => 'Connection failed.',
            FailureCategory.connectTimeout => 'Connection timed out.',
            FailureCategory.sendTimeout => 'Sending timed out.',
            FailureCategory.receiveTimeout => 'Receiving timed out.',
            FailureCategory.certificate => 'Certificate validation failed.',
            FailureCategory.cancelled => 'Request cancelled.',
            FailureCategory.unknown =>
              'Request failed. Raw error details omitted for privacy.',
          },
  );
}

final class _PreviewLimit implements Exception {
  const _PreviewLimit();
}

final class _SafeWalker {
  _SafeWalker(this.sanitizer);
  final CaptureSanitizer sanitizer;
  final seen = HashSet<Object>.identity();
  var nodes = 0;
  var bytes = 0;
  var changed = false;

  Object? walk(Object? value, int depth) {
    if (++nodes > 20000 || depth > 64 || bytes > sanitizer.maxBodyBytes) {
      throw const _PreviewLimit();
    }
    if (value == null || value is bool) {
      bytes += 5;
      return value;
    }
    if (value is num) {
      if (!value.isFinite) {
        changed = true;
        return '<non-finite number>';
      }
      bytes += 24;
      return value;
    }
    if (value is String) {
      if (value.length > sanitizer.maxBodyBytes) throw const _PreviewLimit();
      final safe = sanitizer.text(value);
      bytes += utf8.encode(safe).length + 2;
      changed |= safe != value;
      return safe;
    }
    if (value is Map || value is List) {
      if (!seen.add(value)) {
        changed = true;
        return '<circular reference>';
      }
      try {
        if (value is List) {
          final result = <Object?>[];
          for (final item in value) {
            result.add(walk(item, depth + 1));
          }
          return result;
        }
        final result = <String, Object?>{};
        for (final entry in (value as Map<Object?, Object?>).entries) {
          if (entry.key is! String) throw const _PreviewLimit();
          final key = entry.key! as String;
          if (key.length > 512) throw const _PreviewLimit();
          final safeKey = sanitizer.text(key);
          bytes += key.length + 4;
          if (sanitizer.policy.isSensitive(key)) {
            final token = entry.value;
            result[safeKey] =
                token == CaptureSanitizer.jwtMarker ||
                    token is String &&
                        token.length <= 8192 &&
                        CaptureSanitizer._jwt.hasMatch(token)
                ? CaptureSanitizer.jwtMarker
                : CaptureSanitizer.redacted;
            changed = true;
            if (++nodes > 20000 || bytes > sanitizer.maxBodyBytes) {
              throw const _PreviewLimit();
            }
          } else {
            result[safeKey] = walk(entry.value, depth + 1);
          }
        }
        return result;
      } finally {
        seen.remove(value);
      }
    }
    changed = true;
    return '<unsupported value>';
  }
}

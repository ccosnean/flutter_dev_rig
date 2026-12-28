import 'body_preview.dart';

Map<String, List<String>> _freezeHeaders(Map<String, List<String>> headers) {
  final normalized = <String, List<String>>{};
  for (final entry in headers.entries) {
    normalized
        .putIfAbsent(entry.key.toLowerCase(), () => [])
        .addAll(entry.value);
  }
  return Map.unmodifiable({
    for (final entry in normalized.entries)
      entry.key: List<String>.unmodifiable(entry.value),
  });
}

Map<String, List<String>> _readHeaders(Object? value) => {
  for (final entry in (value as Map<String, Object?>).entries)
    entry.key: (entry.value as List<Object?>).cast<String>(),
};

/// Immutable request data. The session applies its policy before retention.
final class RequestSnapshot {
  RequestSnapshot({
    required String method,
    required this.uri,
    Map<String, List<String>> headers = const {},
    this.body,
  }) : method = method.toUpperCase(),
       headers = _freezeHeaders(headers) {
    if (!RegExp(r"^[!#$%&'*+.^_`|~0-9A-Z-]+$").hasMatch(this.method)) {
      throw ArgumentError('Invalid HTTP method.');
    }
    if (!uri.hasAuthority ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw ArgumentError('An absolute HTTP(S) URI is required.');
    }
  }

  final String method;
  final Uri uri;
  final Map<String, List<String>> headers;
  final BodyPreview? body;

  RequestSnapshot withBodyLimit(int maxBytes) => RequestSnapshot(
    method: method,
    uri: uri,
    headers: headers,
    body: body?.limitedTo(maxBytes),
  );

  Map<String, Object?> toJson() => {
    'method': method,
    'url': uri.toString(),
    'headers': headers,
    if (body != null) 'body': body!.toJson(),
  };

  factory RequestSnapshot.fromJson(Map<String, Object?> json) =>
      RequestSnapshot(
        method: json['method'] as String,
        uri: Uri.parse(json['url'] as String),
        headers: _readHeaders(json['headers']),
        body: json['body'] == null
            ? null
            : BodyPreview.fromJson(json['body'] as Map<String, Object?>),
      );
}

/// An HTTP response exists independently of a transport's success decision.
final class ResponseSnapshot {
  ResponseSnapshot({
    required this.statusCode,
    this.statusMessage,
    Map<String, List<String>> headers = const {},
    this.body,
  }) : headers = _freezeHeaders(headers) {
    if (statusCode < 100 || statusCode > 599) {
      throw ArgumentError('HTTP status must be between 100 and 599.');
    }
  }

  final int statusCode;
  final String? statusMessage;
  final Map<String, List<String>> headers;
  final BodyPreview? body;

  ResponseSnapshot withBodyLimit(int maxBytes) => ResponseSnapshot(
    statusCode: statusCode,
    statusMessage: statusMessage,
    headers: headers,
    body: body?.limitedTo(maxBytes),
  );

  Map<String, Object?> toJson() => {
    'statusCode': statusCode,
    if (statusMessage != null) 'statusMessage': statusMessage,
    'headers': headers,
    if (body != null) 'body': body!.toJson(),
  };

  factory ResponseSnapshot.fromJson(Map<String, Object?> json) =>
      ResponseSnapshot(
        statusCode: json['statusCode'] as int,
        statusMessage: json['statusMessage'] as String?,
        headers: _readHeaders(json['headers']),
        body: json['body'] == null
            ? null
            : BodyPreview.fromJson(json['body'] as Map<String, Object?>),
      );
}

enum FailureCategory {
  response,
  connection,
  connectTimeout,
  sendTimeout,
  receiveTimeout,
  certificate,
  cancelled,
  unknown,
}

/// A failure category with an optional policy-filtered message.
/// Never retain exception objects or call their toString implicitly.
final class FailureSnapshot {
  const FailureSnapshot({required this.category, this.message});

  final FailureCategory category;
  final String? message;

  Map<String, Object?> toJson() => {
    'category': category.name,
    if (message != null) 'message': message,
  };

  factory FailureSnapshot.fromJson(Map<String, Object?> json) =>
      FailureSnapshot(
        category: FailureCategory.values.byName(json['category'] as String),
        message: json['message'] as String?,
      );
}

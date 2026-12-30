import 'dart:convert';

import '../capture/capture_sanitizer.dart';
import '../model/body_preview.dart';
import '../model/network_event.dart';

/// A response to give to some requests instead of sending them.
///
/// It answers one method, origin and path. The query and the request body only
/// matter if [query] and [requestBody] are set. Headers never do.
final class ResponseMock {
  ResponseMock({
    required String method,
    required this.origin,
    required this.path,
    this.pathPattern,
    this.query,
    this.requestBody,
    this.statusCode = 200,
    Map<String, List<String>> headers = const {},
    this.body = '',
    this.once = false,
    this.enabled = true,
  }) : method = method.toUpperCase(),
       headers = Map.unmodifiable({
         for (final MapEntry(:key, :value) in headers.entries)
           key.toLowerCase(): List<String>.unmodifiable(value),
       }) {
    if (statusCode < 100 || statusCode > 599) {
      throw ArgumentError('HTTP status must be between 100 and 599.');
    }
  }

  /// Answers the endpoint of [record] with the response it got.
  ///
  /// Headers that were redacted or that describe the original transfer are left
  /// out. The body is empty if it wasn't captured as text. Without a response,
  /// it starts as an empty JSON object.
  factory ResponseMock.from(CapturedOperation record) {
    final uri = record.request.uri;
    final response = record.deliveredResponse;
    return ResponseMock(
      method: record.request.method,
      origin: uri.origin,
      path: _pathOf(uri),
      statusCode: response?.statusCode ?? 200,
      headers: response == null
          ? const {
              'content-type': ['application/json'],
            }
          : {
              for (final MapEntry(:key, :value) in response.headers.entries)
                if (!_transferHeaders.contains(key) && !value.any(_isOmitted))
                  key: value,
            },
      body: response == null ? '{}' : _bodyText(response.body),
    );
  }

  static const _transferHeaders = {
    'content-length',
    'content-encoding',
    'transfer-encoding',
    'x-dev-rig-omitted',
  };

  static bool _isOmitted(String value) =>
      value.contains(CaptureSanitizer.redacted) ||
      value.contains(CaptureSanitizer.jwtMarker) ||
      value.startsWith('<OMITTED') ||
      value == '<unavailable>';

  static String _bodyText(BodyPreview? body) => switch (body) {
    BodyPreview(kind: BodyKind.json || BodyKind.text, :final text?) => text,
    _ => '',
  };

  static String _pathOf(Uri uri) => uri.path.isEmpty ? '/' : uri.path;

  final String method;

  /// Scheme, host and port, such as `https://api.example.com`.
  final String origin;

  /// The path to answer, or a name for the paths that match [pathPattern].
  final String path;

  /// Matches whole paths. If it's null, the path has to equal [path].
  final RegExp? pathPattern;

  /// The query to answer, without the question mark and in any order. Empty for
  /// requests without one, and null for any.
  final String? query;

  /// The request body to answer, as it's captured. Null for any.
  final String? requestBody;

  final int statusCode;

  /// Lowercase names and their values.
  final Map<String, List<String>> headers;
  final String body;

  /// Whether it switches itself off after one request.
  final bool once;
  final bool enabled;

  /// The same for two mocks that answer the same requests.
  String get key => [
    '$method $origin$path',
    if (query case final query?) '?${_sorted(query)}',
    if (requestBody case final body?) '\n$body',
  ].join();

  static String _sorted(String query) => (query.split('&')..sort()).join('&');

  /// Whether it answers a request with this captured [body].
  bool matches(String method, Uri uri, {String? body}) {
    if (method.toUpperCase() != this.method || uri.origin != origin) {
      return false;
    }
    if (query case final query? when _sorted(query) != _sorted(uri.query)) {
      return false;
    }
    if (requestBody != null && requestBody != body) return false;
    final actual = _pathOf(uri);
    if (pathPattern case final pattern?) {
      final match = pattern.firstMatch(actual);
      return match != null && match.start == 0 && match.end == actual.length;
    }
    return actual == path;
  }

  int get _precision =>
      (pathPattern == null ? 4 : 0) +
      (requestBody == null ? 0 : 2) +
      (query == null ? 0 : 1);

  ResponseMock withEnabled(bool enabled) => ResponseMock(
    method: method,
    origin: origin,
    path: path,
    pathPattern: pathPattern,
    query: query,
    requestBody: requestBody,
    statusCode: statusCode,
    headers: headers,
    body: body,
    once: once,
    enabled: enabled,
  );

  Map<String, Object?> toJson() => {
    'method': method,
    'origin': origin,
    'path': path,
    if (pathPattern case final pattern?)
      'pathPattern': {
        'source': pattern.pattern,
        'caseSensitive': pattern.isCaseSensitive,
        'multiLine': pattern.isMultiLine,
        'unicode': pattern.isUnicode,
        'dotAll': pattern.isDotAll,
      },
    'query': ?query,
    'requestBody': ?requestBody,
    'statusCode': statusCode,
    'headers': headers,
    'body': body,
    'once': once,
    'enabled': enabled,
  };

  factory ResponseMock.fromJson(Map<String, Object?> json) => ResponseMock(
    method: json['method']! as String,
    origin: json['origin']! as String,
    path: json['path']! as String,
    pathPattern: switch (json['pathPattern']) {
      final Map<String, Object?> pattern => RegExp(
        pattern['source']! as String,
        caseSensitive: pattern['caseSensitive']! as bool,
        multiLine: pattern['multiLine']! as bool,
        unicode: pattern['unicode']! as bool,
        dotAll: pattern['dotAll']! as bool,
      ),
      _ => null,
    },
    query: json['query'] as String?,
    requestBody: json['requestBody'] as String?,
    statusCode: json['statusCode']! as int,
    headers: {
      for (final MapEntry(:key, :value)
          in (json['headers']! as Map<String, Object?>).entries)
        key: (value! as List<Object?>).cast<String>(),
    },
    body: json['body']! as String,
    once: json['once']! as bool,
    enabled: json['enabled']! as bool,
  );
}

/// A place that outlives the app for one text. It may throw.
abstract interface class MockStorage {
  /// Null if there is nothing in it.
  String? read();

  /// Replaces the text, or deletes it if [text] is null.
  void write(String? text);
}

/// The mocks of a session. They work while capture is
/// paused, and are lost when the app closes unless [keepIn] is called.
final class ResponseMocks {
  ResponseMocks({this._onChanged});

  final void Function()? _onChanged;
  final _mocks = <String, ResponseMock>{};
  MockStorage? _storage;
  var _isKept = false;

  /// Whether the mocks are still there after a restart. False without a storage
  /// and when it can't be written to.
  bool get isKept => _isKept;

  /// Adds the mocks that are in [storage], and saves all changes to it. Mocks
  /// that were added before win over saved ones for the same requests.
  void keepIn(MockStorage storage) {
    _storage = storage;
    _isKept = true;
    final hadMocks = _mocks.isNotEmpty;
    try {
      if (storage.read() case final text?) {
        final saved = jsonDecode(text) as Map<String, Object?>;
        // Parsed completely first, so that damaged data adds nothing.
        final mocks = [
          if (saved['version'] == _version)
            for (final mock in saved['mocks']! as List<Object?>)
              ResponseMock.fromJson(mock! as Map<String, Object?>),
        ];
        for (final mock in mocks) {
          _mocks.putIfAbsent(mock.key, () => mock);
        }
      }
    } on Object {
      // Unreadable. The next change replaces it.
    }
    if (hadMocks) _write();
    _onChanged?.call();
  }

  static const _version = 1;

  void _write() {
    final storage = _storage;
    if (storage == null) return;
    try {
      storage.write(
        _mocks.isEmpty
            ? null
            : jsonEncode({
                'version': _version,
                'mocks': [for (final mock in _mocks.values) mock.toJson()],
              }),
      );
      _isKept = true;
    } on Object {
      // Full or read-only. The mocks still work until the app closes.
      _isKept = false;
    }
  }

  void _changed() {
    _write();
    _onChanged?.call();
  }

  /// Forgets the mocks without deleting saved ones.
  void close() {
    _storage = null;
    _isKept = false;
    _mocks.clear();
  }

  List<ResponseMock> get all => List.unmodifiable(_mocks.values);

  int get enabledCount => _mocks.values.where((mock) => mock.enabled).length;

  /// Adds [mock], or replaces the one with the same [ResponseMock.key].
  void save(ResponseMock mock) {
    _mocks[mock.key] = mock;
    _changed();
  }

  void remove(ResponseMock mock) {
    if (_mocks.remove(mock.key) != null) _changed();
  }

  void clear() {
    if (_mocks.isEmpty) return;
    _mocks.clear();
    _changed();
  }

  /// The mock for a request, including one that is switched off.
  ResponseMock? find(String method, Uri uri, {String? body}) =>
      _find(_mocks.values, method, uri, body);

  /// The mock that answers a request that is about to be sent. One for a single
  /// request is switched off by this.
  ResponseMock? take(String method, Uri uri, {String? body}) {
    final mock = _find(
      _mocks.values.where((mock) => mock.enabled),
      method,
      uri,
      body,
    );
    if (mock != null && mock.once) save(mock.withEnabled(false));
    return mock;
  }

  /// The one that asks for the most wins: an exact path before a pattern, then
  /// the request body, then the query.
  static ResponseMock? _find(
    Iterable<ResponseMock> mocks,
    String method,
    Uri uri,
    String? body,
  ) {
    ResponseMock? best;
    for (final mock in mocks) {
      if (mock.matches(method, uri, body: body) &&
          (best == null || mock._precision > best._precision)) {
        best = mock;
      }
    }
    return best;
  }
}

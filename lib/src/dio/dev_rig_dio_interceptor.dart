import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

/// Observes Dio without changing requests, responses, errors, or user metadata,
/// and answers requests that have a mock in [NetworkSession.mocks].
///
/// Append after request-mutating interceptors to observe their final metadata.
/// Interceptors after this one don't see the request when a mock answers it.
/// Redirect hops and interceptors that short-circuit later hooks are not visible.
final class DevRigDioInterceptor extends Interceptor {
  DevRigDioInterceptor({required this.session});

  final NetworkSession session;
  final _ids = Expando<String>('dev_rig.operation');
  int _observerErrorCount = 0;

  /// Counts observer failures without retaining exception text or stack traces.
  int get observerErrorCount => _observerErrorCount;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    ResponseMock? mock;
    try {
      final safe = session.sanitizer;
      final canMock = session.mocks.enabledCount > 0;
      final body = options.data == null || !canMock && !session.captureEnabled
          ? null
          : _body(options.data, options.contentType);
      if (canMock) {
        // Mocks are made from captured requests, which are sanitized.
        mock = session.mocks.take(
          options.method,
          safe.uri(options.uri),
          body: body?.text,
        );
      }
      if (session.captureEnabled) {
        _ids[options] = session.startRequest(
          RequestSnapshot(
            method: options.method,
            uri: safe.uri(options.uri),
            headers: safe.headers(options.headers),
            body: body,
          ),
          captureSource: 'dio',
          origin: mock == null ? OutcomeOrigin.network : OutcomeOrigin.mock,
        );
      }
    } on Object {
      _observerErrorCount++;
    }
    if (mock == null) {
      handler.next(options);
    } else {
      unawaited(_answer(options, mock, handler));
    }
  }

  /// Lets another Dio handle the response, so that decoding, response types and
  /// status validation are the same as for a real one. The interceptors of the
  /// app then get the result.
  Future<void> _answer(
    RequestOptions options,
    ResponseMock mock,
    RequestInterceptorHandler handler,
  ) async {
    final dio = Dio()..httpClientAdapter = _MockAdapter(mock);
    try {
      final response = await dio.fetch<dynamic>(options);
      // Dio does this only if it knows the type the app asked for.
      if (response.data == '' && options.responseType == ResponseType.json) {
        response.data = null;
      }
      handler.resolve(response, true);
    } on DioException catch (error) {
      handler.reject(error, true);
    }
  }

  BodyPreview _body(Object? value, String? contentType, {int? size}) {
    final safe = session.sanitizer;
    if (value is FormData) {
      // Do not finalize/read upload streams or retain file names/paths.
      final fields = <String, Object?>{};
      for (final entry in value.fields.take(1000)) {
        fields.putIfAbsent(entry.key, () => <String>[]);
        (fields[entry.key]! as List<String>).add(entry.value);
      }
      fields['_files'] =
          '${value.files.length} file(s); content and names omitted';
      if (value.fields.length > 1000) {
        fields['_omitted'] = 'Additional fields omitted';
      }
      return safe.body(fields, kind: BodyKind.multipart);
    }
    if (value is ResponseBody || value is Stream) {
      return safe.unavailable(
        BodyKind.unknown,
        'Streaming content is not consumed.',
        size: size,
      );
    }
    if (value is TypedData ||
        value is List<int> &&
            contentType?.contains('application/json') != true) {
      return safe.unavailable(
        BodyKind.binary,
        'Binary content is not decoded.',
        size: size,
      );
    }
    return safe.body(value, contentType: contentType, size: size);
  }

  ResponseSnapshot? _response(Response<dynamic>? response) {
    if (response?.statusCode == null) return null;
    final raw = response!;
    final size = int.tryParse(
      raw.headers.value(Headers.contentLengthHeader) ?? '',
    );
    return ResponseSnapshot(
      statusCode: raw.statusCode!,
      statusMessage: session.sanitizer.policy.enabled
          ? null
          : raw.statusMessage,
      headers: session.sanitizer.headers(raw.headers.map),
      body: _body(
        raw.data,
        raw.headers.value(Headers.contentTypeHeader),
        size: size != null && size >= 0 ? size : null,
      ),
    );
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    try {
      final id = _ids[response.requestOptions];
      _ids[response.requestOptions] = null;
      if (id != null && !session.isClosed) {
        session.completeRequest(id, response: _response(response));
      }
    } on Object {
      _observerErrorCount++;
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    try {
      final id = _ids[err.requestOptions];
      _ids[err.requestOptions] = null;
      if (id != null && !session.isClosed) {
        session.completeRequest(
          id,
          response: _response(err.response),
          failure: FailureSnapshot(
            message: session.sanitizer.policy.enabled ? null : err.message,
            category: switch (err.type) {
              DioExceptionType.badResponse => FailureCategory.response,
              DioExceptionType.connectionTimeout =>
                FailureCategory.connectTimeout,
              DioExceptionType.sendTimeout => FailureCategory.sendTimeout,
              DioExceptionType.receiveTimeout => FailureCategory.receiveTimeout,
              DioExceptionType.badCertificate => FailureCategory.certificate,
              DioExceptionType.cancel => FailureCategory.cancelled,
              DioExceptionType.connectionError => FailureCategory.connection,
              DioExceptionType.unknown => FailureCategory.unknown,
              DioExceptionType.transformTimeout =>
                FailureCategory.receiveTimeout,
            },
          ),
        );
      }
    } on Object {
      _observerErrorCount++;
    }
    handler.next(err);
  }
}

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.mock);

  final ResponseMock mock;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // Reports the progress of uploads.
    await requestStream?.drain<void>();
    final body = utf8.encode(mock.body);
    return ResponseBody.fromBytes(
      body,
      mock.statusCode,
      headers: {
        for (final MapEntry(:key, :value) in mock.headers.entries)
          key: [...value],
        Headers.contentLengthHeader: ['${body.length}'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

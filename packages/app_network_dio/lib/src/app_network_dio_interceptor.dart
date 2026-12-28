import 'dart:typed_data';

import 'package:app_network_core/app_network_core.dart';
import 'package:dio/dio.dart';

/// Observes Dio without changing requests, responses, errors, or user metadata.
/// Append after request-mutating interceptors to observe their final metadata.
/// Redirect hops and interceptors that short-circuit later hooks are not visible.
final class AppNetworkDioInterceptor extends Interceptor {
  AppNetworkDioInterceptor({required this.session});

  final AppNetworkSession session;
  final _ids = Expando<String>('app_network.operation');
  int _observerErrorCount = 0;

  /// Counts observer failures without retaining exception text or stack traces.
  int get observerErrorCount => _observerErrorCount;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    try {
      if (session.captureEnabled) {
        final safe = session.sanitizer;
        _ids[options] = session.startRequest(
          RequestSnapshot(
            method: options.method,
            uri: safe.uri(options.uri),
            headers: safe.headers(options.headers),
            body: options.data == null
                ? null
                : _body(options.data, options.contentType),
          ),
          captureSource: 'dio',
        );
      }
    } on Object {
      _observerErrorCount++;
    }
    handler.next(options);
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

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_network_core/app_network_core.dart';
import 'package:app_network_dio/app_network_dio.dart';
import 'package:dio/dio.dart';

Future<void> main(List<String> arguments) async {
  final full = arguments.contains('--full');
  final session = AppNetworkSession(
    captureEnabled: true,
    redactionPolicy: full ? const RedactionPolicy.none() : null,
  );
  final capture = AppNetworkDioInterceptor(session: session);
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:6061'))
    ..interceptors.add(capture);
  void require(bool condition, String message) {
    if (!condition) throw StateError(message);
  }

  try {
    await dio.get<Object?>(
      '/catalog/products?token=client-secret',
      options: Options(headers: {'Authorization': 'Bearer client-secret'}),
    );
    for (final path in ['/checkout', '/unavailable']) {
      try {
        await dio.post<Object?>(path, data: {'password': 'client-secret'});
        throw StateError('Expected HTTP error');
      } on DioException catch (error) {
        require(
          error.response != null,
          'Response body must survive HTTP failure',
        );
      }
    }
    await dio.get<Object?>('/redirect');
    await dio.get<Object?>('/large');
    await dio.get<List<int>>(
      '/binary',
      options: Options(responseType: ResponseType.bytes),
    );
    await Future.wait([
      for (var i = 0; i < 20; i++)
        dio.get<Object?>('/catalog/products?page=$i'),
    ]);
    final token = CancelToken();
    final timer = Timer(const Duration(milliseconds: 50), token.cancel);
    try {
      await dio.get<Object?>('/slow', cancelToken: token);
    } on DioException catch (error) {
      require(
        error.type == DioExceptionType.cancel,
        'Cancellation must propagate',
      );
    }
    timer.cancel();
    try {
      await dio.get<Object?>(
        '/slow',
        options: Options(receiveTimeout: const Duration(milliseconds: 50)),
      );
    } on DioException catch (error) {
      require(
        error.type == DioExceptionType.receiveTimeout,
        'Receive timeout must propagate',
      );
    }
    require(
      session.records.length == 28,
      'Expected 28 captured real HTTP operations',
    );
    require(
      session.records.every((record) => record.status != TrafficStatus.pending),
      'Every observed operation must complete',
    );
    require(
      session.records.any((r) => r.status == TrafficStatus.cancelled),
      'Cancellation must be captured',
    );
    require(
      session.records.any(
        (r) => r.failure?.category == FailureCategory.receiveTimeout,
      ),
      'Timeout must be captured',
    );
    final exported = exportRecording(
      session.snapshot(),
      policy: session.sanitizer.policy,
    );
    for (final secret in ['client-secret', 'backend-secret']) {
      require(
        exported.contains(secret) == full,
        'Export did not follow the capture policy',
      );
    }
    require(
      jsonEncode(session.snapshot().toJson()).contains('backend-secret') ==
          full,
      'Store did not follow the capture policy',
    );
    require(capture.observerErrorCount == 0, 'Observer failed');
    stdout.writeln(
      'Real HTTP smoke passed (${full ? 'full content' : 'redacted'}): 28 requests, redirects, HTTP errors, large/binary bodies, concurrency, cancellation, timeout and capture policy.',
    );
  } finally {
    dio.close(force: true);
    session.close();
  }
}

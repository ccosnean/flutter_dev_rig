import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app_network_core/app_network_core.dart';
import 'package:app_network_dio/app_network_dio.dart';
import 'package:dio/dio.dart';
import 'package:test/test.dart';

class MemoryAdapter implements HttpClientAdapter {
  MemoryAdapter(this.respond);
  final FutureOr<ResponseBody> Function(RequestOptions) respond;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => respond(options);
  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object? value, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(value),
      status,
      headers: {
        'content-type': ['application/json'],
      },
    );

void main() {
  late AppNetworkSession session;
  late Dio dio;
  late AppNetworkDioInterceptor capture;
  setUp(() {
    session = AppNetworkSession(captureEnabled: true);
    capture = AppNetworkDioInterceptor(session: session);
    dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..interceptors.add(capture);
    dio.httpClientAdapter = MemoryAdapter((_) => jsonBody({'ok': true}));
  });
  tearDown(() {
    dio.close(force: true);
    session.close();
  });

  test(
    'JSON integer lists are represented as JSON rather than binary',
    () async {
      dio.httpClientAdapter = MemoryAdapter((_) => jsonBody([1, 2, 3]));
      await dio.post<Object?>(
        '/array',
        data: [1, 2, 3],
        options: Options(contentType: Headers.jsonContentType),
      );
      expect(session.records.single.request.body!.kind, BodyKind.json);
      expect(session.records.single.request.body!.text, '[1,2,3]');
    },
  );

  test(
    'full inspection retains credentials without changing Dio data',
    () async {
      final fullSession = AppNetworkSession(
        captureEnabled: true,
        redactionPolicy: const RedactionPolicy.none(),
      );
      final client = Dio(BaseOptions(baseUrl: 'https://example.test'))
        ..interceptors.add(AppNetworkDioInterceptor(session: fullSession));
      addTearDown(() {
        client.close(force: true);
        fullSession.close();
      });
      client.httpClientAdapter = MemoryAdapter(
        (_) => jsonBody({'token': 'response-secret'}),
      );
      final response = await client.post<Object?>(
        '/path?token=query-secret',
        data: {'password': 'body-secret'},
        options: Options(headers: {'Authorization': 'Bearer header-secret'}),
      );
      final record = fullSession.records.single;
      expect(response.data, {'token': 'response-secret'});
      expect(record.request.headers['authorization'], ['Bearer header-secret']);
      expect(record.request.uri.queryParameters['token'], 'query-secret');
      expect(record.request.body!.text, contains('body-secret'));
      expect(record.deliveredResponse!.body!.text, contains('response-secret'));
      expect(record.deliveredResponse!.body!.isRedacted, isFalse);
    },
  );

  test(
    'redacts before retention without mutating requests, response or extra',
    () async {
      final data = {
        'accessToken': 'body-secret',
        'nested': [
          {'Password': 'nested-secret', 'name': 'Ada'},
        ],
      };
      final extra = {'app_network.operation': 'user-owned', 'custom': 42};
      dio.httpClientAdapter = MemoryAdapter((options) {
        expect(options.headers['Authorization'], 'Bearer header-secret');
        expect(options.extra, extra);
        expect(options.data, data);
        expect(options.queryParameters['token'], 'query-secret');
        return jsonBody({
          'refresh_token': 'response-secret',
          'result': [1, 2],
        });
      });
      final result = await dio.post<Map<String, dynamic>>(
        '/items',
        data: data,
        queryParameters: {'token': 'query-secret'},
        options: Options(
          headers: {'Authorization': 'Bearer header-secret'},
          extra: extra,
        ),
      );
      expect(result.data!['refresh_token'], 'response-secret');
      expect(data['accessToken'], 'body-secret');
      expect(result.requestOptions.extra, extra);
      final wire = jsonEncode(session.snapshot().toJson());
      for (final secret in [
        'body-secret',
        'nested-secret',
        'header-secret',
        'query-secret',
        'response-secret',
      ]) {
        expect(wire, isNot(contains(secret)));
      }
      expect(wire, contains('Ada'));
      expect(session.records.single.status, TrafficStatus.succeeded);
      expect(capture.observerErrorCount, 0);
    },
  );

  test(
    'parallel clients and reverse completion never cross-correlate',
    () async {
      final second = Dio(BaseOptions(baseUrl: 'https://other.test'))
        ..interceptors.add(AppNetworkDioInterceptor(session: session));
      addTearDown(() => second.close(force: true));
      final responses = <String, Completer<ResponseBody>>{};
      Future<ResponseBody> reply(RequestOptions options) =>
          (responses[options.path] = Completer<ResponseBody>()).future;
      dio.httpClientAdapter = MemoryAdapter(reply);
      second.httpClientAdapter = MemoryAdapter(reply);
      final futures = [
        for (var i = 0; i < 20; i++)
          (i.isEven ? dio : second).get<Object?>('/$i'),
      ];
      while (responses.length < 20) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(session.records, hasLength(20));
      for (var i = 19; i >= 0; i--) {
        responses['/$i']!.complete(jsonBody({'index': i}));
      }
      await Future.wait(futures);
      for (final record in session.records) {
        expect(
          jsonDecode(record.deliveredResponse!.body!.text!)['index'],
          int.parse(record.request.uri.path.substring(1)),
        );
      }
      expect(session.records.map((r) => r.id).toSet(), hasLength(20));
    },
  );

  for (final status in [200, 401, 422, 500]) {
    test(
      'HTTP $status preserves original response and client error semantics',
      () async {
        dio.httpClientAdapter = MemoryAdapter(
          (_) =>
              jsonBody({'status': status, 'password': 'secret-value'}, status),
        );
        if (status < 400) {
          expect((await dio.get<Object?>('/status')).statusCode, status);
        } else {
          await expectLater(
            dio.get<Object?>('/status'),
            throwsA(
              isA<DioException>().having(
                (e) => e.response!.statusCode,
                'status',
                status,
              ),
            ),
          );
        }
        final record = session.records.single;
        expect(record.deliveredResponse!.statusCode, status);
        expect(record.deliveredResponse!.body!.text, contains('REDACTED'));
        expect(
          record.status,
          status < 400 ? TrafficStatus.succeeded : TrafficStatus.failed,
        );
      },
    );
  }

  for (final type in DioExceptionType.values.where(
    (type) => type != DioExceptionType.badResponse,
  )) {
    test('preserves $type errors and suppresses raw error messages', () async {
      late DioException original;
      dio.httpClientAdapter = MemoryAdapter((options) {
        original = DioException(
          requestOptions: options,
          type: type,
          message: 'password=hidden-error-secret',
        );
        throw original;
      });
      await expectLater(
        dio.get<Object?>('/failure'),
        throwsA(sameOriginal(() => original)),
      );
      expect(session.records.single.failure, isNotNull);
      expect(
        jsonEncode(session.snapshot().toJson()),
        isNot(contains('hidden-error-secret')),
      );
      expect(capture.observerErrorCount, 0);
    });
  }

  test('actual cancellation completes a pending capture', () async {
    final response = Completer<ResponseBody>();
    dio.httpClientAdapter = MemoryAdapter((_) => response.future);
    final token = CancelToken();
    final future = dio.get<Object?>('/cancel', cancelToken: token);
    while (session.records.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    token.cancel('secret cancel reason');
    await expectLater(
      future,
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.cancel,
        ),
      ),
    );
    expect(session.records.single.status, TrafficStatus.cancelled);
    response.complete(jsonBody({}));
    expect(
      jsonEncode(session.snapshot().toJson()),
      isNot(contains('secret cancel reason')),
    );
  });

  test(
    'streams and binary responses are returned intact without buffering',
    () async {
      dio.httpClientAdapter = MemoryAdapter(
        (_) => ResponseBody.fromBytes([1, 2, 3], 200),
      );
      final response = await dio.get<ResponseBody>(
        '/stream',
        options: Options(responseType: ResponseType.stream),
      );
      expect(
        session.records.single.deliveredResponse!.body!.unavailableReason,
        contains('not consumed'),
      );
      expect(await response.data!.stream.expand((chunk) => chunk).toList(), [
        1,
        2,
        3,
      ]);
      final binary = await dio.get<List<int>>(
        '/bytes',
        options: Options(responseType: ResponseType.bytes),
      );
      expect(binary.data, [1, 2, 3]);
      expect(
        session.records.last.deliveredResponse!.body!.kind,
        BodyKind.binary,
      );
    },
  );

  test(
    'multipart inspection does not finalize files or retain filenames',
    () async {
      final form = FormData.fromMap({
        'password': 'form-secret',
        'description': 'sample',
        'upload': MultipartFile.fromBytes([1, 2], filename: 'private-path.txt'),
      });
      final options = RequestOptions(
        path: 'https://example.test/upload',
        method: 'POST',
        data: form,
      );
      capture.onRequest(options, RequestInterceptorHandler());
      expect(form.isFinalized, isFalse);
      expect(form.files.single.value.isFinalized, isFalse);
      final wire = jsonEncode(session.snapshot().toJson());
      expect(wire, isNot(contains('form-secret')));
      expect(wire, isNot(contains('private-path.txt')));
      expect(wire, contains('sample'));
      expect(session.records.single.request.body!.kind, BodyKind.multipart);
    },
  );

  test(
    'malformed JSON and unsupported data cannot crash observation',
    () async {
      dio.httpClientAdapter = MemoryAdapter(
        (_) => ResponseBody.fromString('{broken password=secret', 200),
      );
      final response = await dio.get<String>(
        '/text',
        options: Options(responseType: ResponseType.plain),
      );
      expect(response.data, '{broken password=secret');
      expect(session.records.single.deliveredResponse!.body!.text, isNull);
    },
  );

  test(
    'pause, clear and close during flight never affect network completion',
    () async {
      for (final action in [
        session.pauseCapture,
        session.clear,
        session.close,
      ]) {
        session.resumeCapture();
        final response = Completer<ResponseBody>();
        dio.httpClientAdapter = MemoryAdapter((_) => response.future);
        final call = dio.get<Object?>('/slow');
        await Future<void>.delayed(const Duration(milliseconds: 5));
        action();
        response.complete(jsonBody({'ok': true}));
        expect((await call).statusCode, 200);
      }
      expect(session.records, isEmpty);
    },
  );

  test('observer exceptions do not affect transport success', () async {
    var calls = 0;
    final broken = AppNetworkSession(
      captureEnabled: true,
      clock: () {
        if (++calls > 1) throw StateError('observer-secret');
        return DateTime.utc(2026);
      },
    );
    addTearDown(broken.close);
    final interceptor = AppNetworkDioInterceptor(session: broken);
    dio.interceptors
      ..clear()
      ..add(interceptor);
    expect((await dio.get<Object?>('/ok')).statusCode, 200);
    expect(interceptor.observerErrorCount, 1);
  });
}

Matcher sameOriginal(DioException Function() value) => predicate<Object?>(
  (error) => identical(error, value()),
  'same exception object',
);

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

class CountingAdapter implements HttpClientAdapter {
  var calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      '{"name":"Real","token":"response-secret"}',
      200,
      headers: {
        'content-type': ['application/json'],
        'content-encoding': ['gzip'],
        'set-cookie': ['sid=cookie-secret'],
        'x-region': ['eu'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late NetworkSession session;
  late CountingAdapter server;
  late Dio dio;

  Dio connect(NetworkSession session, [List<Interceptor> before = const []]) {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = server
      ..interceptors.addAll([
        ...before,
        DevRigDioInterceptor(session: session),
      ]);
    addTearDown(() => dio.close(force: true));
    return dio;
  }

  setUp(() {
    server = CountingAdapter();
    session = NetworkSession(
      captureEnabled: true,
      redactionPolicy: const RedactionPolicy.none(),
    );
    dio = connect(session);
  });
  tearDown(() => session.close());

  ResponseMock mock({
    String method = 'GET',
    String path = '/users/1',
    RegExp? pattern,
    String? query,
    String? requestBody,
    int status = 200,
    String body = '{"name":"Mock"}',
    String contentType = 'application/json',
    bool once = false,
  }) => ResponseMock(
    method: method,
    origin: 'https://example.test',
    path: path,
    pathPattern: pattern,
    query: query,
    requestBody: requestBody,
    statusCode: status,
    headers: {
      'content-type': [contentType],
      'x-mock': ['yes'],
    },
    body: body,
    once: once,
  );

  test('answers without sending, and is recorded as a mock', () async {
    session.mocks.save(mock());
    final response = await dio.get<Map<String, dynamic>>('/users/1?page=2');
    expect(response.data, {'name': 'Mock'});
    expect(response.headers.value('x-mock'), 'yes');
    expect(response.requestOptions.path, '/users/1?page=2');
    expect(server.calls, 0);
    final record = session.records.single;
    expect(record.isMocked, isTrue);
    expect(record.status, TrafficStatus.succeeded);
    expect(record.deliveredResponse!.body!.text, '{"name":"Mock"}');
    expect(record.deliveredResponse!.body!.originalSizeBytes, 15);
    final copy = NetworkRecording.fromJson(
      jsonDecode(jsonEncode(session.snapshot().toJson()))
          as Map<String, Object?>,
    );
    expect(copy.records.single.isMocked, isTrue);
  });

  test('other methods, paths and hosts are still sent', () async {
    session.mocks.save(mock());
    await dio.post<Object?>('/users/1');
    await dio.get<Object?>('/users/12');
    await dio.get<Object?>('https://other.test/users/1');
    expect(server.calls, 3);
    expect(session.records.any((record) => record.isMocked), isFalse);
  });

  test('one for the next request switches off, also in parallel', () async {
    session.mocks.save(mock(once: true));
    final names = await Future.wait([
      for (var i = 0; i < 3; i++)
        dio
            .get<Map<String, dynamic>>('/users/1')
            .then((response) => response.data!['name']),
    ]);
    expect(names, ['Mock', 'Real', 'Real']);
    expect(session.mocks.all.single.enabled, isFalse);
    session.mocks.save(session.mocks.all.single.withEnabled(true));
    final again = await dio.get<Map<String, dynamic>>('/users/1');
    expect(again.data!['name'], 'Mock');
  });

  test('a pattern covers a group of paths, and an exact path wins', () async {
    session.mocks
      ..save(mock(path: '/users/:id', pattern: RegExp('/users/[^/]+')))
      ..save(mock(path: '/users/7', body: '{"name":"Seven"}'));
    Future<Object?> name(String path) async =>
        (await dio.get<Map<String, dynamic>>(path)).data!['name'];
    expect(await name('/users/3'), 'Mock');
    expect(await name('/users/7'), 'Seven');
    expect(await name('/users/3/posts'), 'Real');
  });

  test('a query and a request body can be required', () async {
    session.mocks
      ..save(mock())
      ..save(mock(query: 'a=1&b=2', body: '{"name":"Query"}'))
      ..save(mock(query: '', body: '{"name":"None"}'));
    Future<Object?> get(String path) async =>
        (await dio.get<Map<String, dynamic>>(path)).data!['name'];
    // In any order. Others get the one that asks for less.
    expect(await get('/users/1?b=2&a=1'), 'Query');
    expect(await get('/users/1?a=1'), 'Mock');
    expect(await get('/users/1'), 'None');

    Future<Object?> post(Object? data) async =>
        (await dio.post<Map<String, dynamic>>(
          '/users/1',
          data: data,
        )).data!['name'];
    expect(await post({'q': 'a', 'token': 'secret'}), 'Real');
    session.mocks.save(
      mock(
        method: 'POST',
        requestBody: session.records.last.request.body!.text,
      ),
    );
    expect(await post({'q': 'a', 'token': 'secret'}), 'Mock');
    expect(await post({'q': 'b', 'token': 'secret'}), 'Real');
    expect(await post(null), 'Real');
    // Captured requests aren't needed for it.
    session.pauseCapture();
    expect(await post({'q': 'a', 'token': 'secret'}), 'Mock');
  });

  test('error codes fail as they would from a server', () async {
    session.mocks.save(mock(status: 503, body: '{"error":"down"}'));
    await expectLater(
      dio.get<Object?>('/users/1'),
      throwsA(
        isA<DioException>()
            .having((e) => e.type, 'type', DioExceptionType.badResponse)
            .having((e) => e.response?.statusCode, 'status', 503)
            .having((e) => e.response?.data, 'data', {'error': 'down'}),
      ),
    );
    expect(session.records.single.status, TrafficStatus.failed);
    expect(session.records.single.isMocked, isTrue);
    final accepted = await dio.get<Object?>(
      '/users/1',
      options: Options(validateStatus: (_) => true),
    );
    expect(accepted.statusCode, 503);
    expect(server.calls, 0);
  });

  test('keeps the response type the app asked for', () async {
    session.mocks.save(mock());
    expect((await dio.get<String>('/users/1')).data, '{"name":"Mock"}');
    final bytes = await dio.get<List<int>>(
      '/users/1',
      options: Options(responseType: ResponseType.bytes),
    );
    expect(utf8.decode(bytes.data!), '{"name":"Mock"}');
    final stream = await dio.get<ResponseBody>(
      '/users/1',
      options: Options(responseType: ResponseType.stream),
    );
    expect(await utf8.decodeStream(stream.data!.stream), '{"name":"Mock"}');
  });

  test('an empty body is null for typed calls', () async {
    for (final type in ['application/json', 'text/plain']) {
      session.mocks.save(mock(status: 204, body: '', contentType: type));
      final response = await dio.get<Map<String, dynamic>>('/users/1');
      expect(response.data, isNull);
    }
  });

  test('uploads report progress', () async {
    session.mocks.save(mock(method: 'POST'));
    var sent = 0;
    await dio.post<Object?>(
      '/users/1',
      data: FormData.fromMap({'name': 'Ada'}),
      onSendProgress: (count, _) => sent = count,
    );
    expect(sent, greaterThan(0));
    expect(server.calls, 0);
  });

  test('interceptors of the app see mocked responses and errors', () async {
    final seen = <int?>[];
    final client = connect(session, [
      InterceptorsWrapper(
        onResponse: (response, handler) {
          seen.add(response.statusCode);
          handler.next(response);
        },
        onError: (error, handler) {
          seen.add(error.response?.statusCode);
          handler.next(error);
        },
      ),
    ]);
    session.mocks.save(mock());
    await client.get<Object?>('/users/1');
    session.mocks.save(mock(status: 401));
    await expectLater(
      client.get<Object?>('/users/1'),
      throwsA(isA<DioException>()),
    );
    expect(seen, [200, 401]);
  });

  test('works while capture is paused, and stops when closed', () async {
    session
      ..mocks.save(mock())
      ..pauseCapture();
    await dio.get<Object?>('/users/1');
    expect(server.calls, 0);
    expect(session.records, isEmpty);
    session.close();
    await dio.get<Object?>('/users/1');
    expect(server.calls, 1);
  });

  test('changes are reported, and clearing records keeps mocks', () async {
    var changes = 0;
    session.changes.listen((_) => changes++);
    session.mocks.save(mock());
    await pumpEventQueue();
    expect(changes, 1);
    session.clear();
    expect(session.mocks.all, hasLength(1));
  });

  test('is made from a request, ready to send again', () async {
    await dio.get<Object?>('/users/1?page=2');
    final made = ResponseMock.from(session.records.single);
    expect(made.key, 'GET https://example.test/users/1');
    expect(made.headers, {
      'content-type': ['application/json'],
      'set-cookie': ['sid=cookie-secret'],
      'x-region': ['eu'],
    });
    expect(made.body, contains('"name":"Real"'));
    session.mocks.save(made);
    final response = await dio.get<Map<String, dynamic>>('/users/1');
    expect(response.data, {'name': 'Real', 'token': 'response-secret'});
    expect(server.calls, 1);
  });

  test('works with redaction, and leaves out redacted headers', () async {
    final redacted = NetworkSession(captureEnabled: true);
    addTearDown(redacted.close);
    final client = connect(redacted);
    // The path has a secret in it, so the captured one differs.
    await client.get<Object?>('/token/abc?key=secret');
    final made = ResponseMock.from(redacted.records.single);
    expect(made.headers.keys, ['content-type', 'x-region']);
    redacted.mocks.save(made);
    await client.get<Object?>('/token/abc?key=secret');
    expect(server.calls, 1);
    expect(redacted.records.last.isMocked, isTrue);
  });

  test('starts with an empty object when there was no response', () {
    session.startRequest(
      RequestSnapshot(method: 'get', uri: Uri.parse('https://example.test')),
    );
    final made = ResponseMock.from(session.records.single);
    expect((made.path, made.statusCode, made.body), ('/', 200, '{}'));
    expect(made.matches('GET', Uri.parse('https://example.test/')), isTrue);
  });
}

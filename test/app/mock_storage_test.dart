import 'dart:io';

import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_dev_rig/src/app/mock_storage_io.dart';
import 'package:flutter_test/flutter_test.dart';

class BrokenStorage implements MockStorage {
  @override
  String? read() => throw const FileSystemException('unreadable');

  @override
  void write(String? text) => throw const FileSystemException('full');
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('dev_rig_test'));
  tearDown(() => folder.deleteSync(recursive: true));

  File file() => File('${folder.path}/saved/dev_rig_mocks.json');

  /// Mocks as a newly started app has them.
  ResponseMocks start([ResponseMocks? mocks]) =>
      (mocks ?? ResponseMocks())
        ..keepIn(FileMockStorage('${folder.path}/saved'));

  ResponseMock mock({
    String path = '/users/1',
    int status = 200,
    bool once = false,
  }) => ResponseMock(
    method: 'GET',
    origin: 'https://example.test',
    path: path,
    statusCode: status,
    once: once,
  );

  test('everything about a mock survives a restart', () {
    start().save(
      ResponseMock(
        method: 'POST',
        origin: 'https://example.test:8443',
        path: '/users/:id',
        pathPattern: RegExp('/USERS/[^/]+', caseSensitive: false),
        query: 'page=2',
        requestBody: '{"q":1}',
        statusCode: 422,
        headers: {
          'set-cookie': ['a=1', 'b=2'],
        },
        body: '{"name":"Zoë 🙂"}',
        once: true,
        enabled: false,
      ),
    );
    final mocks = start();
    expect(mocks.isKept, isTrue);
    final saved = mocks.all.single;
    expect((saved.query, saved.requestBody), ('page=2', '{"q":1}'));
    expect(
      saved.matches(
        'POST',
        Uri.parse('https://example.test:8443/users/7?page=2'),
        body: '{"q":1}',
      ),
      isTrue,
    );
    expect(saved.statusCode, 422);
    expect(saved.headers, {
      'set-cookie': ['a=1', 'b=2'],
    });
    expect(saved.body, '{"name":"Zoë 🙂"}');
    expect((saved.once, saved.enabled), (true, false));
  });

  test('used and deleted mocks stay that way', () {
    start()
      ..save(mock(once: true))
      ..save(mock(path: '/other'))
      ..take('GET', Uri.parse('https://example.test/users/1'));
    final mocks = start();
    expect(mocks.all.map((mock) => mock.enabled), [false, true]);
    mocks
      ..remove(mocks.all.first)
      ..remove(mocks.all.first);
    expect(file().existsSync(), isFalse);
    expect(start().all, isEmpty);
  });

  test('closing a session keeps saved mocks', () {
    final session = NetworkSession();
    start(session.mocks).save(mock());
    session.close();
    expect(session.mocks.all, isEmpty);
    expect(start().all, hasLength(1));
  });

  test('mocks added in code win and are saved', () {
    start()
      ..save(mock())
      ..save(mock(path: '/other'));
    final mocks = start(ResponseMocks()..save(mock(status: 503)));
    expect(mocks.all.map((mock) => mock.statusCode), [503, 200]);
    expect(start().all.map((mock) => mock.statusCode), [503, 200]);
  });

  test('damaged and unknown data is ignored until the next change', () {
    for (final text in [
      '{"version":1,"mo',
      '{"version":2,"mocks":[{}]}',
      '{"version":1,"mocks":[{"method":"GET"}]}',
      '[]',
    ]) {
      file()
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      final mocks = start();
      expect(mocks.all, isEmpty, reason: text);
      expect(file().readAsStringSync(), text);
      mocks.save(mock());
      expect(start().all, hasLength(1));
    }
  });

  test('mocks work without a usable storage', () {
    final mocks = ResponseMocks()..keepIn(BrokenStorage());
    mocks.save(mock());
    expect(mocks.all, hasLength(1));
    expect(mocks.isKept, isFalse);
  });

  test('tests do not share mocks', () => expect(deviceMockStorage(), isNull));
}

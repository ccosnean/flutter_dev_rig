import 'dart:convert';

import 'package:app_network_core/app_network_core.dart';
import 'package:test/test.dart';

void main() {
  test('JSON paths correctly escape special keys and pointers', () {
    final model = JsonTreeModel(
      jsonEncode({
        'a.b': [
          {'quote"slash/~': true},
        ],
      }),
    );
    final node = model.nodes.last;
    expect(node.path, r'$["a.b"][0]["quote\"slash/~"]');
    expect(node.pointer, '/a.b/0/quote"slash~1~0');
    expect(model.copyValue(node.index), 'true');
  });
  test('JSON search finds collapsed descendants and reveal expands their ancestors', () {
    final model = JsonTreeModel(
      '{"nested":{"deep":[{"needle":"found"}]},"other":null}',
    );
    expect(model.visible.length, 3);
    final found = model.search('found').single;
    expect(model.visible, isNot(contains(found)));
    model.reveal(found);
    expect(model.visible, contains(found));
    expect(model.copyValue(0), contains('needle'));
  });
  test('JSON scalars, large arrays, depth limits and expansion caps are deliberate', () {
    for (final value in ['null', 'true', '3', '"hello"', '[]', '{}']) {
      expect(JsonTreeModel(value).nodes.first.value, jsonDecode(value));
    }
    final model = JsonTreeModel(
      jsonEncode(List.generate(5000, (i) => {'index': i})),
    );
    expect(model.nodes.length, 10001);
    expect(model.expandAll(maxContainers: 10), isFalse);
    expect(model.expanded, hasLength(10));
    expect(
      () => JsonTreeModel('${'[' * 70}null${']' * 70}'),
      throwsFormatException,
    );
    expect(() => JsonTreeModel('{broken'), throwsFormatException);
  });
  test('exactly 1 MiB of JSON is indexed within the advertised limit', () {
    final text = jsonEncode({'payload': 'x' * (1024 * 1024 - 14)});
    expect(utf8.encode(text).length, 1024 * 1024);
    final watch = Stopwatch()..start();
    expect(JsonTreeModel(text).nodes.length, 2);
    watch.stop();
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(() => JsonTreeModel('$text '), throwsFormatException);
  });
  test(
    'recognizers use context, validate dates and never decode JWT claims',
    () {
      expect(recognizeValue(1792834860, key: 'user_id'), isNull);
      expect(
        recognizeValue(1792834860, key: 'created_at')!.kind,
        RecognizedKind.epoch,
      );
      expect(recognizeValue('2026-02-31'), isNull);
      expect(recognizeValue('2026-10-24')!.detail, contains('date only'));
      expect(
        recognizeValue('2026-10-24T12:00:00')!.detail,
        contains('timezone unspecified'),
      );
      expect(
        recognizeValue('4d7c2482-348b-4bc5-9167-e54c45bbcd21')!.kind,
        RecognizedKind.uuid,
      );
      final jwt = recognizeValue('<REDACTED:JWT>')!;
      expect(jwt.detail, contains('not retained'));
      expect(
        recognizeValue('https://user:pass@example.test/?token=secret')!.detail,
        isNot(contains('secret')),
      );
      expect(recognizeValue('a' * 10000), isNull);
    },
  );
  test('Base64 preview is bounded and recursively sanitizes decoded JSON', () {
    final encoded = base64.encode(
      utf8.encode('{"password":"secret","theme":"dark"}'),
    );
    expect(
      recognizeValue(encoded, key: 'encoded')!.kind,
      RecognizedKind.base64,
    );
    expect(decodeBase64Preview(encoded), isNot(contains('secret')));
    expect(decodeBase64Preview(encoded), contains('dark'));
    expect(decodeBase64Preview('invalid'), contains('Not valid'));
    expect(decodeBase64Preview('a' * 4097), contains('limit'));
  });

  late AppNetworkSession session;
  setUp(
    () => session = AppNetworkSession(
      captureEnabled: true,
      limits: SessionLimits(maxRecords: 1500),
    ),
  );
  tearDown(() => session.close());
  CapturedOperation add(
    String path, {
    int code = 200,
    String host = 'example.test',
    String method = 'GET',
    Duration elapsed = const Duration(milliseconds: 100),
  }) {
    final id = session.startRequest(
      RequestSnapshot(
        method: method,
        uri: Uri.parse('https://$host$path'),
        headers: {
          'Authorization': ['Bearer private-header'],
        },
        body: BodyPreview(
          kind: BodyKind.json,
          text: jsonEncode({
            'password': 'private-body',
            'name': "O'Reilly",
            'literal': r'$(not executed)',
          }),
        ),
      ),
    )!;
    session.completeRequest(
      id,
      response: ResponseSnapshot(statusCode: code),
      elapsed: elapsed,
      failure: code >= 400
          ? const FailureSnapshot(category: FailureCategory.response)
          : null,
    );
    return session.records.last;
  }

  test(
    'filters compose and status is independent from retained HTTP bodies',
    () {
      add('/items/1', code: 500, elapsed: const Duration(seconds: 1));
      add('/items/2', code: 200);
      add('/other', code: 500, method: 'POST');
      expect(
        const TrafficQuery(
          search: 'items',
          status: StatusFilter.serverError,
          method: 'GET',
          minimumElapsed: Duration(milliseconds: 500),
        ).apply(session.records),
        hasLength(1),
      );
      expect(
        const TrafficQuery(
          search: 'private-header',
          searchBodies: true,
        ).apply(session.records),
        isEmpty,
      );
      expect(
        const TrafficQuery(
          search: "O'Reilly",
          searchBodies: true,
        ).apply(session.records),
        hasLength(3),
      );
      expect(
        const TrafficQuery().apply(session.records).first.request.uri.path,
        '/other',
      );
    },
  );
  test('endpoint grouping is conservative and scoped by origin and method', () {
    add('/reports/2025');
    add('/reports/2026');
    add('/reports/2026', host: 'other.test');
    add('/reports/2026', method: 'POST');
    expect(groupEndpoints(session.records), hasLength(4));
    final groups = groupEndpoints(
      session.records,
      rules: [
        EndpointRule(
          pattern: RegExp(r'^/reports/\d+$'),
          template: '/reports/:year',
        ),
      ],
    );
    expect(groups, hasLength(3));
    expect(groups.first.records, hasLength(2));
    expect(groups.first.averageElapsed, const Duration(milliseconds: 100));
    final tree = buildPathTree(session.records);
    expect(tree.children, hasLength(2));
    expect(tree.count, 4);
  });
  test('export and POSIX cURL quoting do not restore secrets or interpolate shell input', () {
    final record = add('/items?token=private-query');
    final curl = formatCurl(record);
    final json = exportRecording(session.snapshot());
    for (final secret in ['private-query', 'private-header', 'private-body']) {
      expect(curl, isNot(contains(secret)));
      expect(json, isNot(contains(secret)));
    }
    expect(curl, contains("O'\"'\"'Reilly"));
    expect(curl, contains(r'$(not executed)'));
    expect(curl, contains('--globoff'));
    expect(
      NetworkRecording.fromJson(jsonDecode(json) as Map<String, Object?>)
          .records,
      hasLength(1),
    );
  });
  test(
    '1,200 records stay bounded and query/group projections remain practical',
    () {
      for (var i = 0; i < 1200; i++) {
        add('/items/${i % 12}', code: i % 7 == 0 ? 500 : 200);
      }
      final watch = Stopwatch()..start();
      final results = const TrafficQuery(status: StatusFilter.serverError)
          .apply(session.records);
      expect(results, isNotEmpty);
      expect(groupEndpoints(session.records), hasLength(12));
      expect(buildPathTree(session.records).count, 1200);
      expect(
        session.retainedBytes,
        lessThanOrEqualTo(session.limits.maxRetainedBytes),
      );
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    },
  );
}

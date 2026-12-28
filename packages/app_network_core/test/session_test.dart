import 'dart:async';

import 'package:app_network_core/app_network_core.dart';
import 'package:test/test.dart';

RequestSnapshot request([String path = '/items']) =>
    RequestSnapshot(method: 'GET', uri: Uri.parse('https://example.test$path'));

void main() {
  late AppNetworkSession session;
  final epoch = DateTime.utc(2026, 10, 23, 12);

  setUp(() {
    session = AppNetworkSession(
      captureEnabled: true,
      sessionId: 'test-session',
      clock: () => epoch,
    );
  });
  tearDown(() => session.close());

  test(
    'recording is opt-in and disabled operations do not invoke the clock',
    () {
      var clockCalls = 0;
      final disabled = AppNetworkSession(
        clock: () {
          clockCalls++;
          return epoch;
        },
      );
      addTearDown(disabled.close);
      expect(disabled.captureEnabled, isFalse);
      expect(disabled.startRequest(request()), isNull);
      expect(disabled.records, isEmpty);
      expect(clockCalls, 1);
      disabled.resumeCapture();
      expect(disabled.startRequest(request()), isNotNull);
    },
  );

  test(
    'overlapping requests keep identity and order across reverse completion',
    () {
      final ids = [
        for (var i = 0; i < 20; i++) session.startRequest(request('/$i'))!,
      ];
      final pending = session.records;
      for (var i = ids.length - 1; i >= 0; i--) {
        expect(
          session.completeRequest(
            ids[i],
            response: ResponseSnapshot(
              statusCode: 200,
              headers: {
                'x-request': ['$i'],
              },
            ),
            elapsed: Duration(microseconds: i + 1),
          ),
          isTrue,
        );
      }
      expect(session.records.map((record) => record.id), ids);
      expect(
        session.records.map((record) => record.sequence),
        orderedEquals(List.generate(20, (i) => i + 1)),
      );
      expect(
        pending.every((record) => record.status == TrafficStatus.pending),
        isTrue,
      );
      for (var i = 0; i < ids.length; i++) {
        final record = session.records[i];
        expect(record.deliveredResponse!.headers['x-request'], ['$i']);
        expect(record.attempts.single.id, pending[i].attempts.single.id);
        expect(record.attempts.single.operationId, record.id);
      }
      expect(
        session.completeRequest(
          ids.first,
          response: ResponseSnapshot(statusCode: 204),
        ),
        isFalse,
      );
    },
  );

  test(
    'HTTP failure retains response body and differs from transport errors',
    () {
      final id = session.startRequest(request())!;
      session.completeRequest(
        id,
        response: ResponseSnapshot(
          statusCode: 500,
          body: BodyPreview(
            kind: BodyKind.json,
            text: '{"error":"unavailable"}',
          ),
        ),
        failure: const FailureSnapshot(category: FailureCategory.response),
      );
      final record = session.records.single;
      expect(record.status, TrafficStatus.failed);
      expect(record.deliveredResponse!.statusCode, 500);
      expect(record.deliveredResponse!.body!.text, contains('unavailable'));
      expect(record.attempts.single.statusCode, 500);

      final offline = session.startRequest(request())!;
      session.completeRequest(
        offline,
        failure: const FailureSnapshot(category: FailureCategory.connection),
      );
      expect(session.records.last.deliveredResponse, isNull);
      expect(
        session.records.last.failure!.category,
        FailureCategory.connection,
      );
    },
  );

  test('status code alone does not decide transport success', () {
    final id = session.startRequest(request())!;
    session.completeRequest(id, response: ResponseSnapshot(statusCode: 500));
    expect(session.records.single.status, TrafficStatus.succeeded);
    expect(session.records.single.deliveredResponse!.statusCode, 500);
  });

  test('cancellation has a distinct terminal state', () {
    final id = session.startRequest(request())!;
    session.completeRequest(
      id,
      failure: const FailureSnapshot(category: FailureCategory.cancelled),
    );
    expect(session.records.single.status, TrafficStatus.cancelled);
    expect(
      session.records.single.attempts.single.failureCategory,
      FailureCategory.cancelled,
    );
  });

  test('pause rejects new records while in-flight records can finish', () {
    final id = session.startRequest(request())!;
    session.pauseCapture();
    expect(session.startRequest(request()), isNull);
    expect(
      session.completeRequest(id, response: ResponseSnapshot(statusCode: 200)),
      isTrue,
    );
    session.resumeCapture();
    expect(session.startRequest(request()), isNotNull);
  });

  test('clear cannot resurrect pending records or reuse their IDs', () {
    final id = session.startRequest(request())!;
    session.clear();
    expect(session.retainedBytes, 0);
    expect(
      session.completeRequest(id, response: ResponseSnapshot(statusCode: 200)),
      isFalse,
    );
    final next = session.startRequest(request())!;
    expect(next, isNot(id));
    expect(session.records.single.sequence, 2);
  });

  test('FIFO retention also evicts pending records without resurrection', () {
    final bounded = AppNetworkSession(
      captureEnabled: true,
      limits: SessionLimits(maxRecords: 2),
    );
    addTearDown(bounded.close);
    final evicted = bounded.startRequest(request())!;
    final retained = bounded.startRequest(request())!;
    final newest = bounded.startRequest(request())!;
    expect(bounded.records.map((record) => record.id), [retained, newest]);
    expect(
      bounded.completeRequest(
        evicted,
        response: ResponseSnapshot(statusCode: 200),
      ),
      isFalse,
    );
  });

  test('byte budget is enforced for starts and larger completions', () {
    final bounded = AppNetworkSession(
      sessionId: 'bounded',
      captureEnabled: true,
      limits: SessionLimits(maxRetainedBytes: 4000),
    );
    addTearDown(bounded.close);
    for (var i = 0; i < 10; i++) {
      bounded.startRequest(request());
      expect(bounded.retainedBytes, lessThanOrEqualTo(4000));
    }
    expect(bounded.records.length, lessThan(10));
    final id = bounded.records.last.id;
    expect(
      bounded.completeRequest(
        id,
        response: ResponseSnapshot(
          statusCode: 200,
          headers: {
            'x-large-value': ['x' * 4000],
          },
        ),
      ),
      isFalse,
    );
    expect(bounded.records.any((record) => record.id == id), isFalse);
    expect(bounded.retainedBytes, lessThanOrEqualTo(4000));

    expect(
      bounded.startRequest(
        RequestSnapshot(
          method: 'GET',
          uri: Uri.parse('https://example.test/${'x' * 4000}'),
        ),
      ),
      isNull,
    );
  });

  test('body caps count UTF-8 bytes and omit oversized JSON intact', () {
    final bounded = AppNetworkSession(
      captureEnabled: true,
      limits: SessionLimits(maxBodyPreviewBytes: 4),
    );
    addTearDown(bounded.close);
    final original = BodyPreview(
      kind: BodyKind.text,
      text: 'ééé',
      isRedacted: true,
    );
    final id = bounded.startRequest(
      RequestSnapshot(
        method: 'POST',
        uri: Uri.parse('https://example.test/items'),
        body: original,
      ),
    )!;
    final body = bounded.records.single.request.body!;
    expect(body.text, isNull);
    expect(body.isTruncated, isTrue);
    expect(body.isRedacted, isTrue);
    expect(body.unavailableReason, isNotEmpty);
    expect(
      body.originalSizeBytes,
      isNull,
    ); // Do not fabricate transferred size.
    expect(original.text, 'ééé');
    bounded.completeRequest(
      id,
      response: ResponseSnapshot(
        statusCode: 200,
        body: BodyPreview(kind: BodyKind.json, text: '{"a":1}'),
      ),
    );
    expect(bounded.records.single.deliveredResponse!.body!.text, isNull);
  });

  test('snapshots, header values and attempts are detached and immutable', () {
    final headers = <String, List<String>>{
      'X-Test': ['one'],
      'x-test': ['two'],
    };
    final snapshot = RequestSnapshot(
      method: 'get',
      uri: Uri.parse('https://example.test/'),
      headers: headers,
    );
    final id = session.startRequest(snapshot)!;
    headers['X-Test']!.add('mutated');
    headers.clear();
    final before = session.snapshot();
    expect(before.records.single.request.headers, {
      'x-test': ['one', 'two'],
    });
    expect(() => before.records.clear(), throwsUnsupportedError);
    expect(
      () => before.records.single.request.headers.clear(),
      throwsUnsupportedError,
    );
    expect(
      () => before.records.single.request.headers['x-test']!.clear(),
      throwsUnsupportedError,
    );
    expect(
      () => before.records.single.attempts.clear(),
      throwsUnsupportedError,
    );
    session.completeRequest(id, response: ResponseSnapshot(statusCode: 200));
    session.clear();
    expect(before.records.single.status, TrafficStatus.pending);
  });

  test(
    'coalesced notifications let consumers read every retained record',
    () async {
      final sizes = <int>[];
      final subscription = session.changes.listen(
        (_) => sizes.add(session.records.length),
      );
      addTearDown(subscription.cancel);
      for (var i = 0; i < 20; i++) {
        session.startRequest(request());
      }
      await Future<void>.delayed(Duration.zero);
      expect(sizes, [20]);
      session.clear();
      await Future<void>.delayed(Duration.zero);
      expect(sizes, [20, 0]);
    },
  );

  test(
    'close is idempotent, clears memory and closes the change stream',
    () async {
      final done = Completer<void>();
      final subscription = session.changes.listen(
        (_) {},
        onDone: done.complete,
      );
      addTearDown(subscription.cancel);
      final id = session.startRequest(request())!;
      session.close();
      session.close();
      session.clear();
      session.resumeCapture();
      expect(session.isClosed, isTrue);
      expect(session.captureEnabled, isFalse);
      expect(session.records, isEmpty);
      expect(session.retainedBytes, 0);
      expect(session.startRequest(request()), isNull);
      expect(
        session.completeRequest(
          id,
          response: ResponseSnapshot(statusCode: 200),
        ),
        isFalse,
      );
      await done.future;
    },
  );

  test(
    'invalid completion leaves pending record available for valid completion',
    () {
      final id = session.startRequest(request())!;
      expect(() => session.completeRequest(id), throwsArgumentError);
      expect(
        () => session.completeRequest(
          id,
          response: ResponseSnapshot(statusCode: 200),
          elapsed: const Duration(microseconds: -1),
        ),
        throwsArgumentError,
      );
      expect(
        () => session.completeRequest(
          id,
          failure: const FailureSnapshot(category: FailureCategory.response),
        ),
        throwsArgumentError,
      );
      expect(session.records.single.status, TrafficStatus.pending);
      expect(
        session.completeRequest(
          id,
          response: ResponseSnapshot(statusCode: 200),
        ),
        isTrue,
      );
    },
  );

  test('wall-clock rollback does not create a negative duration', () {
    var now = epoch;
    final timed = AppNetworkSession(captureEnabled: true, clock: () => now);
    addTearDown(timed.close);
    final id = timed.startRequest(request())!;
    now = epoch.subtract(const Duration(days: 1));
    timed.completeRequest(id, response: ResponseSnapshot(statusCode: 200));
    expect(timed.records.single.elapsed!.isNegative, isFalse);
    expect(timed.records.single.endedAtUtc, now);
  });

  test('configuration rejects unbounded or negative limits', () {
    expect(() => SessionLimits(maxRecords: 0), throwsArgumentError);
    expect(() => SessionLimits(maxRetainedBytes: 0), throwsArgumentError);
    expect(() => SessionLimits(maxBodyPreviewBytes: -1), throwsArgumentError);
    expect(
      () => SessionLimits(maxBodyPreviewBytes: 1024 * 1024 + 1),
      throwsArgumentError,
    );
  });
}

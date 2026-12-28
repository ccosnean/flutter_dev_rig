import 'dart:convert';

import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late NetworkSession session;
  setUp(
    () => session = NetworkSession(
      captureEnabled: true,
      sessionId: 'wire-session',
    ),
  );
  tearDown(() => session.close());

  String start() => session.startRequest(
    RequestSnapshot(
      method: 'POST',
      uri: Uri.parse('https://example.test/items?page=1'),
      headers: {
        'Accept': ['application/json', 'text/plain'],
      },
      body: BodyPreview(
        kind: BodyKind.json,
        text: '{"nested":[true,null,3]}',
        isRedacted: true,
      ),
    ),
  )!;

  Map<String, Object?> document() =>
      jsonDecode(jsonEncode(session.snapshot().toJson()))
          as Map<String, Object?>;

  test(
    'round trip preserves pending, success, response failure and cancellation',
    () {
      start();
      session.completeRequest(
        start(),
        response: ResponseSnapshot(statusCode: 201),
        elapsed: const Duration(microseconds: 1234),
      );
      session.completeRequest(
        start(),
        response: ResponseSnapshot(
          statusCode: 422,
          body: BodyPreview(kind: BodyKind.json, text: '{"error":"invalid"}'),
        ),
        failure: const FailureSnapshot(
          category: FailureCategory.response,
          message: 'Validation failed',
        ),
      );
      session.completeRequest(
        start(),
        failure: const FailureSnapshot(category: FailureCategory.cancelled),
      );
      final json = document();
      final restored = NetworkRecording.fromJson(json);
      expect(restored.toJson(), json);
      expect(restored.records.map((record) => record.status), [
        TrafficStatus.pending,
        TrafficStatus.succeeded,
        TrafficStatus.failed,
        TrafficStatus.cancelled,
      ]);
      expect(restored.records[1].elapsed!.inMicroseconds, 1234);
      expect(restored.records.first.startedAtUtc.isUtc, isTrue);
      expect(
        () => restored.records.first.request.headers['accept']!.add('mutation'),
        throwsUnsupportedError,
      );
    },
  );

  test('empty recordings round trip', () {
    expect(NetworkRecording.fromJson(document()).toJson(), document());
  });

  test('unknown additive fields are ignored', () {
    start();
    final json = document()..['newOptionalField'] = 'ignored';
    (json['records'] as List<Object?>)
            .cast<Map<String, Object?>>()
            .first['futureMetadata'] =
        true;
    expect(NetworkRecording.fromJson(json).records, hasLength(1));
  });

  test('missing, fractional and future schema versions are rejected', () {
    for (final version in [null, 1.0, 2, '1']) {
      expect(
        () =>
            NetworkRecording.fromJson(document()..['schemaVersion'] = version),
        throwsFormatException,
      );
    }
  });

  test('invalid input yields safe errors without embedding input data', () {
    final json = document()
      ..['session'] = {'sessionId': 'id', 'startedAt': 'secret-date-value'};
    expect(
      () => NetworkRecording.fromJson(json),
      throwsA(
        isA<FormatException>().having(
          (error) => error.toString(),
          'safe message',
          isNot(contains('secret-date-value')),
        ),
      ),
    );
    expect(
      () => NetworkRecording.fromJson({'schemaVersion': 1}),
      throwsFormatException,
    );
  });

  test('invalid states, associations, ordering and enums are rejected', () {
    start();
    start();
    for (final mutate in <void Function(Map<String, Object?>)>[
      (record) => record['state'] = 'invented',
      (record) => record['sessionId'] = 'foreign-session',
      (record) => record['sequence'] = 0,
      (record) => record['attempts'] = <Object?>[],
      (record) => record['state'] = 'succeeded',
      (record) => record['elapsedUs'] = -1,
    ]) {
      final json = document();
      mutate((json['records'] as List<Object?>).first as Map<String, Object?>);
      expect(() => NetworkRecording.fromJson(json), throwsFormatException);
    }
    final json = document();
    final records = json['records'] as List<Object?>;
    records[1] = records[0];
    expect(() => NetworkRecording.fromJson(json), throwsFormatException);
  });

  test('body metadata and size limits survive serialization', () {
    final body = BodyPreview(
      kind: BodyKind.binary,
      originalSizeBytes: 2048,
      unavailableReason: 'Binary content is not inspected.',
    );
    expect(BodyPreview.fromJson(body.toJson()).toJson(), body.toJson());
    expect(
      () => BodyPreview(
        kind: BodyKind.text,
        text: 'x' * (BodyPreview.hardLimitBytes + 1),
      ),
      throwsArgumentError,
    );
    expect(() => BodyPreview(kind: BodyKind.text), throwsArgumentError);
    expect(
      () => BodyPreview(
        kind: BodyKind.text,
        text: 'value',
        unavailableReason: 'none',
      ),
      throwsArgumentError,
    );
  });

  test('request validation excludes unsupported URLs', () {
    for (final url in ['/relative', 'file:///tmp/data']) {
      expect(
        () => RequestSnapshot(method: 'GET', uri: Uri.parse(url)),
        throwsArgumentError,
      );
    }
    expect(
      () => RequestSnapshot(
        method: 'GET\r\nX-Test: injected',
        uri: Uri.parse('https://example.test/'),
      ),
      throwsArgumentError,
    );
  });
}

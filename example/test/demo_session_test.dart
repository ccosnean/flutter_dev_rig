import 'dart:convert';

import 'package:dev_rig_showcase/demo_session.dart';
import 'package:flutter_dev_rig/headless.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  NetworkSession createSession([DemoClock? clock]) => NetworkSession(
    captureEnabled: true,
    redactionPolicy: const RedactionPolicy.none(),
    clock: clock?.now,
  );

  Iterable<RecognizedValue> inHeaders(Map<String, List<String>> values) => [
    for (final MapEntry(:key, :value) in values.entries)
      ?recognizeHeader(key, value, policy: const RedactionPolicy.none()),
  ];

  Iterable<RecognizedValue> inBody(BodyPreview? body) sync* {
    if (body?.kind != BodyKind.json || body?.text == null) return;
    for (final node in JsonTreeModel(body!.text!).nodes) {
      if (recognizeValue(node.value, key: node.key) case final value?) {
        yield value;
      }
    }
  }

  test('shows every outcome, body and recognized value', () {
    final session = createSession();
    loadDemoSession(session);
    final records = session.records;
    expect(records, hasLength(27));
    expect(records.map(StatusFilter.of).toSet(), StatusFilter.values.toSet());
    expect({
      for (final record in records) ...[
        ?record.request.body?.kind,
        ?record.deliveredResponse?.body?.kind,
      ],
    }, containsAll(BodyKind.values.toSet()..remove(BodyKind.unknown)));
    expect({
      for (final record in records) ...[
        for (final value in [
          ...inHeaders(record.request.headers),
          ...inHeaders(record.request.uri.queryParametersAll),
          ...inBody(record.request.body),
          ...inHeaders(record.deliveredResponse?.headers ?? const {}),
          ...inBody(record.deliveredResponse?.body),
        ])
          value.kind,
      ],
    }, RecognizedKind.values.toSet());
    session.close();
  });

  test('tokens decode, and checkout fails because one expired', () {
    final session = createSession();
    loadDemoSession(session);
    final records = session.records;
    final tokens = [
      for (final record in records)
        for (final values in record.request.headers.values)
          for (final value in values)
            if (looksLikeJwt(value)) decodeJwtPreview(value),
    ];
    expect(tokens, isNotEmpty);
    expect(tokens.any((token) => token.encrypted), isFalse);
    expect(
      records
          .map((record) => record.request.body?.text)
          .nonNulls
          .where((text) => text.contains('payment_token'))
          .map((text) => (jsonDecode(text) as Map)['payment_token'] as String)
          .every((token) => decodeJwtPreview(token).encrypted),
      isTrue,
    );

    final expired = records.singleWhere(
      (record) => record.deliveredResponse?.statusCode == 401,
    );
    final token = decodeJwtPreview(
      expired.request.headers['authorization']!.single,
    );
    final lifetime = token.times['exp']!.difference(token.times['iat']!);
    expect(lifetime, const Duration(seconds: 11));
    session.close();
  });

  test('shows every header that decodes into parts', () {
    final session = createSession();
    loadDemoSession(session);
    expect(
      {
        for (final record in session.records)
          for (final headers in [
            record.request.headers,
            record.request.uri.queryParametersAll,
            record.deliveredResponse?.headers ?? const {},
          ])
            for (final value in inHeaders(headers))
              if (value.kind == RecognizedKind.header) value.label,
      },
      {
        'Cookies',
        'Challenge',
        'Trace',
        'Links',
        'Server timing',
        'Security policy',
        'Digest',
        'Content disposition',
        'AWS credential',
      },
    );
    session.close();
  });

  test('loading gives the calls their own times', () {
    final now = DateTime.utc(2026, 10, 24, 9, 41);
    final clock = DemoClock(() => now);
    final session = createSession(clock);
    loadDemoSession(session, clock: clock);
    final records = session.records;
    expect(records.last.startedAtUtc, now);
    expect(
      records.first.startedAtUtc,
      now.subtract(const Duration(seconds: 19)),
    );
    expect(
      records.first.endedAtUtc!.difference(records.first.startedAtUtc),
      records.first.elapsed,
    );
    expect(clock.now(), now);
    session.close();
  });

  test('repeats for a stress check', () {
    final session = createSession();
    loadDemoSession(session, count: 100);
    expect(session.records, hasLength(100));
    session.close();
  });

  testWidgets('plays the same calls one after another', (tester) async {
    final session = createSession();
    final playing = playDemoSession(session);
    await tester.pump(const Duration(seconds: 1));
    expect(session.records.length, inInclusiveRange(5, 7));
    await tester.pump(const Duration(seconds: 30));
    await playing;
    expect(session.records, hasLength(27));
    expect(
      session.records.where((r) => r.status == TrafficStatus.pending),
      hasLength(1),
    );
    session.close();
  });
}

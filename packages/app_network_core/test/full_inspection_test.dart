import 'dart:convert';

import 'package:app_network_core/app_network_core.dart';
import 'package:test/test.dart';

String encode(Object? value) =>
    base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
String token(Object? claims) =>
    '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode(claims)}.c2ln';

void main() {
  const policy = RedactionPolicy.none();
  test('full capture retains credentials through session, search and exports', () {
    final session = AppNetworkSession(
      captureEnabled: true,
      redactionPolicy: policy,
    );
    addTearDown(session.close);
    final jwt = token({'sub': 'user', 'password': 'claim-secret'});
    final url = Uri.parse(
      'https://user:pass@example.test/auth?token=query-secret#fragment',
    );
    final id = session.startRequest(
      RequestSnapshot(
        method: 'POST',
        uri: url,
        headers: {
          'authorization': ['Bearer $jwt'],
        },
        body: BodyPreview(
          kind: BodyKind.json,
          text: jsonEncode({'password': 'body-secret', 'token': jwt}),
        ),
      ),
    )!;
    session.completeRequest(
      id,
      response: ResponseSnapshot(
        statusCode: 200,
        headers: {
          'set-cookie': ['session=cookie-secret'],
        },
        body: BodyPreview(
          kind: BodyKind.json,
          text: '{"secret":"response-secret"}',
        ),
      ),
    );
    final record = session.records.single;
    expect(record.request.uri, url);
    expect(record.request.headers['authorization'], ['Bearer $jwt']);
    expect(record.request.body!.isRedacted, isFalse);
    expect(record.deliveredResponse!.headers['set-cookie'], [
      'session=cookie-secret',
    ]);
    expect(
      const TrafficQuery(
        search: 'body-secret',
        searchBodies: true,
      ).apply(session.records),
      hasLength(1),
    );
    final output = exportRecording(session.snapshot(), policy: policy);
    for (final secret in [
      'query-secret',
      'body-secret',
      'response-secret',
      'cookie-secret',
      jwt,
    ]) {
      expect(output, contains(secret));
    }
    expect(formatRecordJson(record, policy: policy), contains(jwt));
    expect(formatCurl(record, policy: policy), contains(jwt));
    // Redacted export remains an explicit alternative for full-content records.
    expect(exportRecording(session.snapshot()), isNot(contains('body-secret')));
    expect(formatCurl(record), isNot(contains(jwt)));
  });

  test(
    'full inspection retains text and Base64 content but keeps preview bounds',
    () {
      final capture = CaptureSanitizer(policy: policy);
      expect(
        capture.body('password=plain-secret').text,
        'password=plain-secret',
      );
      expect(
        capture
            .preview(
              BodyPreview(kind: BodyKind.json, text: '{broken password=raw'),
            )!
            .text,
        '{broken password=raw',
      );
      expect(capture.body({'value': 'x' * 10000}).text, contains('x' * 10000));
      expect(
        CaptureSanitizer(
          policy: policy,
          maxBodyBytes: 20,
        ).body('x' * 21).isTruncated,
        isTrue,
      );
      expect(
        decodeBase64Preview(
          base64.encode(utf8.encode('plain-secret')),
          policy: policy,
        ),
        'plain-secret',
      );
      expect(
        recognizeValue(
          'https://example.test/?token=secret',
          policy: policy,
        )!.detail,
        contains('secret'),
      );
    },
  );

  test(
    'JWT decodes unpadded Base64URL and Bearer values without redaction',
    () {
      final jwt = token({
        'sub': 'ユーザー',
        'password': 'secret',
        'exp': 1792834860,
        'iat': 0,
        'nbf': 1792834800.5,
      });
      expect(looksLikeJwt('Bearer $jwt'), isTrue);
      final result = decodeJwtPreview('Bearer $jwt');
      expect(jsonDecode(result.headerJson)['alg'], 'HS256');
      expect(jsonDecode(result.claimsJson!)['sub'], 'ユーザー');
      expect(result.claimsJson, contains('secret'));
      expect(result.times['exp']!.millisecondsSinceEpoch, 1792834860000);
      expect(result.times['nbf']!.millisecondsSinceEpoch, 1792834800500);
      expect(result.encrypted, isFalse);
      expect(recognizeValue(jwt)!.label, 'JWT · decode');
    },
  );

  test('encrypted tokens only decode the protected header', () {
    final result = decodeJwtPreview(
      '${encode({'alg': 'dir', 'enc': 'A256GCM'})}..aXY.Y2lwaGVy.dGFn',
    );
    expect(result.encrypted, isTrue);
    expect(result.claimsJson, isNull);
    expect(result.times, isEmpty);
  });

  test(
    'invalid, oversized, deeply nested and unsupported tokens fail predictably',
    () {
      for (final value in [
        'not-a-token',
        'a.b.c',
        token([1, 2]),
        token({'exp': 'tomorrow'}).replaceFirst('ey', '!y'),
        'a' * 16385,
        '${encode({'alg': 'HS256', 'b64': false})}.e30.c2ln',
      ]) {
        expect(() => decodeJwtPreview(value), throwsFormatException);
      }
      Object? nested;
      for (var i = 0; i < 35; i++) {
        nested = {'a': nested};
      }
      expect(() => decodeJwtPreview(token(nested)), throwsFormatException);
      expect(decodeJwtPreview(token({'exp': 1e100})).times, isEmpty);
      expect(
        decodeJwtPreview(
          '${encode({'alg': 'none'})}.${encode({'sub': 'unsigned'})}.',
        ).claimsJson,
        contains('unsigned'),
      );
    },
  );

  test(
    'expanded lines form valid pretty JSON including keys, arrays and commas',
    () {
      final source = {
        'a.b': [
          1,
          {'quoted"key': true},
          <Object?>[],
          <String, Object?>{},
        ],
        'nil': null,
      };
      final tree = JsonTreeModel(jsonEncode(source))
        ..expandAll(maxContainers: 50000);
      expect(
        jsonDecode(tree.lines.map((line) => line.text).join('\n')),
        source,
      );
      expect(tree.lines.where((line) => line.closing).length, 3);
      tree.toggle(1);
      expect(tree.lines.any((line) => line.value.contains('…')), isTrue);
      expect(tree.lines.length, lessThan(8));
    },
  );
}

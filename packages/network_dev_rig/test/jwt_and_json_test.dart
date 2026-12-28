import 'dart:convert';

import 'package:dev_rig_core/dev_rig_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:network_dev_rig/analysis.dart';

String encode(Object? value) =>
    base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
String token(Object? claims) =>
    '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode(claims)}.c2ln';

void main() {
  const policy = RedactionPolicy.none();
  test('body search finds full-capture content', () {
    final session = NetworkSession(
      captureEnabled: true,
      redactionPolicy: policy,
    );
    addTearDown(session.close);
    session.startRequest(
      RequestSnapshot(
        method: 'POST',
        uri: Uri.parse('https://example.test/auth'),
        body: BodyPreview(
          kind: BodyKind.json,
          text: jsonEncode({'password': 'body-secret'}),
        ),
      ),
    );
    expect(
      const TrafficQuery(
        search: 'body-secret',
        searchBodies: true,
      ).apply(session.records),
      hasLength(1),
    );
  });

  test('full inspection keeps Base64 and URL content visible', () {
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
  });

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

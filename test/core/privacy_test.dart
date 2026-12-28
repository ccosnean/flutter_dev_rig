import 'dart:convert';

import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('safe URLs do not gain an empty query delimiter', () {
    expect(
      CaptureSanitizer()
          .uri(Uri.parse('https://example.test/items'))
          .toString(),
      'https://example.test/items',
    );
  });
  test('embedded signed URLs are sanitized recursively with a depth bound', () {
    final raw = Uri.https('example.test', '/', {
      'next': 'https://nested.test/?key=nested-secret&X-Amz-Signature=signed-secret',
    });
    final safe = CaptureSanitizer().uri(raw).toString();
    expect(safe, isNot(contains('nested-secret')));
    expect(safe, isNot(contains('signed-secret')));
  });
  test('sanitization is idempotent for scalar JSON and JWT markers', () {
    final sanitizer = CaptureSanitizer();
    final scalar = sanitizer.body('"hello"');
    expect(sanitizer.preview(scalar)!.text, scalar.text);
    final token = sanitizer.body({
      'token': 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJkZW1vIn0.signature',
    });
    expect(sanitizer.preview(token)!.text, token.text);
  });
  test(
    'recursive redaction normalizes keys and preserves only a JWT marker',
    () {
      final safe = CaptureSanitizer();
      const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJzZWNyZXQifQ.signature';
      final preview = safe.body({
        'accessToken': jwt,
        'list': [
          {'pass_word': 'secret'},
        ],
        'free': jwt,
        'date': '2026-10-23T12:00:00Z',
      });
      expect(preview.text, isNot(contains(jwt)));
      expect(preview.text, isNot(contains('secret')));
      expect(preview.text, contains('REDACTED:JWT'));
      expect(preview.text, contains('2026-10-23'));
      expect(preview.isRedacted, isTrue);
    },
  );

  test('URLs remove user info, fragments, repeated sensitive queries and signed keys', () {
    final uri = CaptureSanitizer().uri(
      Uri.parse(
        'https://user:password@example.test/items?token=one&token=two&X-Amz-Signature=signature&page=1#secret',
      ),
    );
    expect(uri.userInfo, isEmpty);
    expect(uri.hasFragment, isFalse);
    expect(uri.queryParametersAll['token'], ['<REDACTED>']);
    expect(uri.queryParameters['X-Amz-Signature'], '<REDACTED>');
    expect(uri.queryParameters['page'], '1');
  });

  test('custom rules are additive and headers are case insensitive', () {
    final safe = CaptureSanitizer(
      policy: RedactionPolicy(
        additionalSensitiveKeys: ['employeeId'],
        sensitiveKeyPatterns: [RegExp('^private')],
      ),
    );
    expect(
      safe
          .headers({
            'AUTHORIZATION': 'a',
            'Set-Cookie': ['b'],
            'X-Api-Key': 'c',
          })
          .values
          .every((values) => values.single == '<REDACTED>'),
      isTrue,
    );
    expect(
      safe.body({'employee_id': 'a', 'privateValue': 'b', 'token': 'c'}).text,
      '{"employee_id":"<REDACTED>","privateValue":"<REDACTED>","token":"<REDACTED>"}',
    );
  });

  test(
    'large, cyclic, deep and arbitrary objects have bounded safe previews',
    () {
      final safe = CaptureSanitizer(maxBodyBytes: 1024);
      expect(safe.body('x' * 1000000).isTruncated, isTrue);
      final cyclic = <String, Object?>{};
      cyclic['self'] = cyclic;
      expect(safe.body(cyclic).text, contains('circular'));
      Object? deep = 0;
      for (var i = 0; i < 100; i++) {
        deep = [deep];
      }
      expect(safe.body(deep).isTruncated, isTrue);
      expect(safe.body(Object()).text, '"<unsupported value>"');
    },
  );

  test('form bodies redact before being retained and keep their kind', () {
    final safe = CaptureSanitizer();
    final form = safe.body(
      'username=ada&password=secret',
      contentType: 'application/x-www-form-urlencoded',
    );
    expect(form.kind, BodyKind.form);
    expect(safe.preview(form)!.text, form.text);
    expect(form.text, isNot(contains('secret')));
  });

  test('store sanitizes direct model input, including failure messages', () {
    final session = NetworkSession(captureEnabled: true);
    addTearDown(session.close);
    final id = session.startRequest(
      RequestSnapshot(
        method: 'POST',
        uri: Uri.parse('https://example.test/?secret=raw'),
        headers: {
          'Authorization': ['raw'],
        },
        body: BodyPreview(kind: BodyKind.json, text: '{"password":"raw"}'),
      ),
    )!;
    session.completeRequest(
      id,
      failure: const FailureSnapshot(
        category: FailureCategory.connection,
        message: 'raw',
      ),
    );
    expect(jsonEncode(session.snapshot().toJson()), isNot(contains('raw')));
  });
}

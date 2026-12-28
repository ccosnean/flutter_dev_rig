import 'dart:convert';

import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

String encode(Object? value) =>
    base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
String token(Object? claims) =>
    '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode(claims)}.c2ln';

void main() {
  const policy = RedactionPolicy.none();
  test('full capture retains credentials through session and exports', () {
    final session = NetworkSession(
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

  test('full capture retains text but keeps preview bounds', () {
    final capture = CaptureSanitizer(policy: policy);
    expect(capture.body('password=plain-secret').text, 'password=plain-secret');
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
  });
}

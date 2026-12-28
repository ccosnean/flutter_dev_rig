import 'dart:convert';

import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late NetworkSession session;
  setUp(
    () => session = NetworkSession(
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
}

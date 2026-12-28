import 'dart:convert';

import '../capture/capture_sanitizer.dart';
import '../model/network_event.dart';
import '../model/network_recording.dart';

/// Policy-aware serialization; credentials are redacted unless a policy opts out.
Map<String, Object?> safeRecordJson(
  CapturedOperation record, {
  RedactionPolicy? policy,
}) {
  final safe = CaptureSanitizer(policy: policy, maxBodyBytes: 1024 * 1024);
  return record.toJson()
    ..['request'] = safe.request(record.request).toJson()
    ..['captureSource'] = safe.text(record.captureSource)
    ..update(
      'delivered',
      (_) => safe.response(record.deliveredResponse!).toJson(),
      ifAbsent: () => null,
    )
    ..update(
      'failure',
      (_) => safe.failure(record.failure!).toJson(),
      ifAbsent: () => null,
    )
    ..removeWhere((key, value) => value == null);
}

String formatRecordJson(CapturedOperation record, {RedactionPolicy? policy}) =>
    const JsonEncoder.withIndent('  ')
        .convert(safeRecordJson(record, policy: policy));

String exportRecording(NetworkRecording recording, {RedactionPolicy? policy}) =>
    const JsonEncoder.withIndent('  ').convert({
      ...recording.toJson(),
      'records': recording.records
          .map((record) => safeRecordJson(record, policy: policy))
          .toList(),
    });

String _shellQuote(String value) => "'${value.replaceAll("'", "'\"'\"'")}'";

/// POSIX-shell cURL command. Unsupported/truncated bodies are explicitly omitted.
String formatCurl(CapturedOperation record, {RedactionPolicy? policy}) {
  final request = CaptureSanitizer(
    policy: policy,
    maxBodyBytes: 1024 * 1024,
  ).request(record.request);
  final parts = [
    'curl --globoff',
    '--request ${_shellQuote(request.method)}',
    _shellQuote(request.uri.toString()),
  ];
  for (final header in request.headers.entries) {
    if ([
      'content-length',
      'host',
      'transfer-encoding',
      'connection',
    ].contains(header.key)) {
      continue;
    }
    for (final value in header.value) {
      parts.add('--header ${_shellQuote('${header.key}: $value')}');
    }
  }
  final body = request.body;
  var note = '';
  if (body != null) {
    if (body.text != null &&
        !body.isTruncated &&
        (body.kind.name == 'json' || body.kind.name == 'text')) {
      parts.add('--data-raw ${_shellQuote(body.text!)}');
    } else {
      note = '# Body omitted: this preview is unavailable, truncated, or not a replayable body.\n';
    }
  }
  return '$note${parts.join(' \\\n  ')}';
}

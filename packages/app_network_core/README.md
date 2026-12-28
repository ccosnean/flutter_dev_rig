# app_network_core

Pure Dart models, sanitization, bounded session storage, query/group projections,
JSON tree indexing, recognizers and safe JSON/POSIX cURL formatters. No runtime
Flutter, Dio or third-party dependency.

```dart
final session = AppNetworkSession(captureEnabled: true);
final id = session.startRequest(RequestSnapshot(
  method: 'GET', uri: Uri.parse('https://example.test/items?token=secret'),
));
if (id != null) {
  session.completeRequest(id, response: ResponseSnapshot(statusCode: 200));
}
final results = const TrafficQuery(status: StatusFilter.success).apply(session.records);
final safeJson = exportRecording(session.snapshot());
session.close();
```

Import `package:app_network_core/app_network_core.dart`. Recording defaults to off.
The session applies its capture policy before retention. Use
`redactionPolicy: const RedactionPolicy.none()` for full-content inspection.
`decodeJwtPreview(token)` decodes bounded header/claims locally without verification.
Formatters accept `policy: const RedactionPolicy.none()` to preserve captured content. Structural model constructors and wire
codecs do not themselves sanitize; use CaptureSanitizer and safe export formatters
when operating independently. Read the repository README, privacy and wire-format
notes for bounds, lifetime, error semantics and limitations.

Development preview only; publish_to is disabled and licensing/naming are pending.

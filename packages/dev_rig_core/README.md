# dev_rig_core

The pure Dart base shared by the Dev Rig packages: models, sanitization, bounded
session storage, the portable recording format and safe JSON/POSIX cURL formatters.
No runtime Flutter, Dio or third-party dependency. Flutter apps get it through
`flutter_dev_rig`.

```dart
final session = NetworkSession(captureEnabled: true);
final id = session.startRequest(RequestSnapshot(
  method: 'GET', uri: Uri.parse('https://example.test/items?token=secret'),
));
if (id != null) {
  session.completeRequest(id, response: ResponseSnapshot(statusCode: 200));
}
final safeJson = exportRecording(session.snapshot());
session.close();
```

Import `package:dev_rig_core/dev_rig_core.dart`. Recording defaults to off.
The session applies its capture policy before retention. Use
`redactionPolicy: const RedactionPolicy.none()` for full-content inspection.
Formatters accept `policy: const RedactionPolicy.none()` to preserve captured content. Structural model constructors and wire
codecs do not themselves sanitize; use CaptureSanitizer and safe export formatters
when operating independently. Read the [repository README](https://github.com/ccosnean/flutter_dev_rig#readme),
[privacy](https://github.com/ccosnean/flutter_dev_rig/blob/main/docs/privacy.md) and
[wire-format](https://github.com/ccosnean/flutter_dev_rig/blob/main/docs/wire-format-v1.md) notes for bounds,
lifetime, error semantics and limitations.

This is a preview release; the API may change. MIT licensed. See [LICENSE](LICENSE).

# dev_rig_core

The pure Dart base shared by the Dev Rig packages: captured request models, redaction,
an in-memory session with size limits, a portable recording format, and JSON and cURL
export. It has no dependencies.

**Building a Flutter app?** Use [flutter_dev_rig](https://pub.dev/packages/flutter_dev_rig) instead. It
includes this package and has the complete setup example.

Use `dev_rig_core` directly to record traffic from another HTTP client, or to work with
recordings in a command-line tool.

## Install

```sh
dart pub add dev_rig_core
```

## Use

```dart
import 'package:dev_rig_core/dev_rig_core.dart';

void main() {
  final session = NetworkSession(captureEnabled: true);

  final id = session.startRequest(RequestSnapshot(
    method: 'GET',
    uri: Uri.parse('https://example.test/items?token=secret'),
  ));
  if (id != null) {
    session.completeRequest(id, response: ResponseSnapshot(statusCode: 200));
  }

  print(exportRecording(session.snapshot())); // The token is redacted.
  session.close();
}
```

For Dio, [dio_dev_rig](https://pub.dev/packages/dio_dev_rig) does this for you.

## Good to know

- Capture is off until you pass `captureEnabled: true`.
- The session redacts credentials before storing anything. To keep full content, pass
  `redactionPolicy: const RedactionPolicy.none()` to the session and
  `policy: const RedactionPolicy.none()` to the export functions.
- Models and wire codecs don't redact on their own. If you use them without a session,
  use `CaptureSanitizer` and the export functions.
- When a session reaches its limits, the oldest records are dropped first.

The [wire format](https://github.com/ccosnean/flutter_dev_rig/blob/main/docs/wire-format-v1.md) describes recordings.

## The Dev Rig packages

| Package | What it does |
| --- | --- |
| [flutter_dev_rig](https://pub.dev/packages/flutter_dev_rig) | The main package: build switch and theme. Start here. |
| [network_dev_rig](https://pub.dev/packages/network_dev_rig) | The network inspector screen, JSON explorer and JWT decoding. |
| [dio_dev_rig](https://pub.dev/packages/dio_dev_rig) | Records the traffic of a Dio client. |
| **dev_rig_core** (this package) | Shared pure Dart base: session, redaction and export. Installed for you. |

## More

- [Full guide and showcase app](https://github.com/ccosnean/flutter_dev_rig#readme)
- [Privacy and redaction](https://github.com/ccosnean/flutter_dev_rig/blob/main/docs/privacy.md)
- [Report an issue](https://github.com/ccosnean/flutter_dev_rig/issues)

This is a preview release, so the API may change. MIT licensed.

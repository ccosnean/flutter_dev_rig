# network_dev_rig

The Dev Rig network inspector. Depends on `flutter_dev_rig` and Flutter, not Dio.

![Dev Rig network inspector](https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/docs/images/inspector-desktop-dark.png)

```dart
import 'package:network_dev_rig/network_dev_rig.dart';

Navigator.of(context).push(MaterialPageRoute<void>(
  builder: (_) => NetworkInspectorScreen(session: session),
));
```

The caller owns/closes the session. The inspector supports a resizable desktop
split, mobile detail routes, dark/light themes, filters, grouping, policy-aware clipboard
exports and a searchable, fully expanded pretty JSON explorer. Public reusable widgets include
NetworkRequestDetails(record: record), NetworkSessionSummary(session: session)
and JsonExplorer(text: capturedJson). Models and themes come from `flutter_dev_rig`.
`package:network_dev_rig/analysis.dart` exposes the JSON index, JWT decoding,
recognizers and traffic queries without Flutter, for command-line tools.

The session selects redacted or full-content capture. For standalone widgets, pass
`redactionPolicy: const RedactionPolicy.none()` when inspecting full-content data.
JWT actions decode header/claims locally without verifying signatures. There is no global navigator key, telemetry, network
client, DevTools bridge or response substitution inside this package.

Run the [repository showcase](https://github.com/ccosnean/flutter_dev_rig#try-the-showcase) for synthetic and real local
HTTP examples. This is a preview release; the API may change. MIT licensed. See [LICENSE](LICENSE).

# app_network_flutter

Responsive Flutter inspector widgets, depending on core and Flutter, not Dio.

```dart
import 'package:app_network_flutter/app_network_flutter.dart';

Navigator.of(context).push(MaterialPageRoute<void>(
  builder: (_) => AppNetworkInspector(session: session),
));
```

The caller owns/closes the session. The inspector supports a resizable desktop
split, mobile detail routes, dark/light themes, filters, grouping, policy-aware clipboard
exports and a searchable, fully expanded pretty JSON explorer. Public reusable widgets include
AppNetworkRequestDetails(record: record), AppNetworkSessionSummary(session: session)
and JsonExplorer(text: capturedJson). Theme factories are AppNetworkTheme.light()
and AppNetworkTheme.dark(). Core model and recognizer APIs are imported separately.

The session selects redacted or full-content capture. For standalone widgets, pass
`redactionPolicy: const RedactionPolicy.none()` when inspecting full-content data.
JWT actions decode header/claims locally without verifying signatures. There is no global navigator key, telemetry, network
client, DevTools bridge or response substitution inside this package.

Run the repository showcase for synthetic and real local HTTP examples. Naming and
licensing remain pending; the package is not published.

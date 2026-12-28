# network_dev_rig

A network inspector screen for Flutter apps. Browse captured requests, explore JSON,
find failed and slow calls, decode JWTs, and copy requests as JSON or cURL.

![Dev Rig network inspector showing sample requests](https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/docs/images/inspector-desktop-dark.png)

It's part of Dev Rig. Start with [flutter_dev_rig](https://pub.dev/packages/flutter_dev_rig), which has the
complete setup example. This package shows traffic; [dio_dev_rig](https://pub.dev/packages/dio_dev_rig)
records it.

## Install

```sh
flutter pub add flutter_dev_rig network_dev_rig dio_dev_rig
```

## Use

Open the inspector with the same session your interceptor records into:

```dart
if (devRigEnabled) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => NetworkInspectorScreen(session: session),
  ));
}
```

`devRigEnabled` and `NetworkSession` come from
[flutter_dev_rig](https://pub.dev/packages/flutter_dev_rig). Your app owns the session and closes it.

The inspector has a resizable split view on desktop, separate detail pages on phones,
light and dark themes, filters, and grouping by endpoint or path.

To group paths that contain IDs, describe them:

```dart
NetworkInspectorScreen(
  session: session,
  endpointRules: [
    EndpointRule(pattern: RegExp(r'^/users/[^/]+$'), template: '/users/:id'),
  ],
)
```

## Use the parts separately

- `NetworkRequestDetails(record: record)` shows one request.
- `NetworkSessionSummary(session: session)` shows a session overview.
- `JsonExplorer(text: json)` is a searchable JSON viewer.

`NetworkRequestDetails` and `JsonExplorer` redact by default. Pass
`redactionPolicy: const RedactionPolicy.none()` to show full content.

Command-line tools can import `package:network_dev_rig/analysis.dart` for the JSON
index, JWT decoding, value recognizers and traffic queries. It doesn't import Flutter.

## Good to know

- JWTs are decoded on the device. Signatures aren't verified.
- The package has no telemetry and makes no network requests.

## The Dev Rig packages

| Package | What it does |
| --- | --- |
| [flutter_dev_rig](https://pub.dev/packages/flutter_dev_rig) | The main package: build switch and theme. Start here. |
| **network_dev_rig** (this package) | The network inspector screen, JSON explorer and JWT decoding. |
| [dio_dev_rig](https://pub.dev/packages/dio_dev_rig) | Records the traffic of a Dio client. |
| [dev_rig_core](https://pub.dev/packages/dev_rig_core) | Shared pure Dart base: session, redaction and export. Installed for you. |

## More

- [Full guide and showcase app](https://github.com/ccosnean/flutter_dev_rig#readme)
- [Privacy and redaction](https://github.com/ccosnean/flutter_dev_rig/blob/main/docs/privacy.md)
- [Report an issue](https://github.com/ccosnean/flutter_dev_rig/issues)

This is a preview release, so the API may change. MIT licensed.

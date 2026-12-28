# flutter_dev_rig

Developer tools that live inside your Flutter app and stay out of your production
builds.

Dev Rig is a small family of packages. The first tool is a network inspector: see every
request your app makes, explore the JSON, find failed and slow calls, decode JWTs, and
copy a request as cURL, all on the device you're testing on.

![Dev Rig network inspector showing sample requests](https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/docs/images/inspector-desktop-dark.png)

`flutter_dev_rig` is the package every Dev Rig app starts with. It provides:

- **`devRigEnabled`**, a compile-time switch: on in debug and profile builds, off in
  release builds.
- **`DevRigTheme.light()`** and **`DevRigTheme.dark()`**, optional ready-made themes.
- Everything in [dev_rig_core](https://pub.dev/packages/dev_rig_core), including `NetworkSession` and
  `RedactionPolicy`.

The tools are separate packages, so you add only the ones you need.

## Install

For the network inspector with [Dio](https://pub.dev/packages/dio):

```sh
flutter pub add dio flutter_dev_rig network_dev_rig dio_dev_rig
```

## Use

```dart
import 'package:dio/dio.dart';
import 'package:dio_dev_rig/dio_dev_rig.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:network_dev_rig/network_dev_rig.dart';

// Holds the captured requests in memory. Capture is off unless you enable it.
final session = NetworkSession(captureEnabled: true);
final dio = Dio();

void main() {
  if (devRigEnabled) {
    dio.interceptors.add(DevRigDioInterceptor(session: session));
  }
  runApp(const MaterialApp(home: HomePage()));
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => dio.get<Object?>('https://pub.dev/api/packages/dio'),
        child: const Text('Send a request'),
      ),
    ),
    floatingActionButton: devRigEnabled
        ? FloatingActionButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NetworkInspectorScreen(session: session),
              ),
            ),
            child: const Icon(Icons.bug_report),
          )
        : null,
  );
}
```

Send a request, then tap the bug button to inspect it. You choose how the inspector
opens; a built-in menu and gesture are planned but don't exist yet.

Credentials such as `Authorization` headers and tokens are redacted before they're
stored. To see the real values while debugging, create the session with
`redactionPolicy: const RedactionPolicy.none()`.

## Keep it out of production

Put every use of Dev Rig behind `if (devRigEnabled) { … }` or
`devRigEnabled ? … : …`, as above. The compiler can then drop the code from release
builds. The packages don't check the switch for you: code outside those guards ships.

To include Dev Rig in a release build, such as staging:

```sh
flutter build apk --dart-define=DEV_RIG=true
```

## The Dev Rig packages

| Package | What it does |
| --- | --- |
| **flutter_dev_rig** (this package) | The main package: build switch and theme. Start here. |
| [network_dev_rig](https://pub.dev/packages/network_dev_rig) | The network inspector screen, JSON explorer and JWT decoding. |
| [dio_dev_rig](https://pub.dev/packages/dio_dev_rig) | Records the traffic of a Dio client. |
| [dev_rig_core](https://pub.dev/packages/dev_rig_core) | Shared pure Dart base: session, redaction and export. Installed for you. |

## More

- [Full guide and showcase app](https://github.com/ccosnean/flutter_dev_rig#readme)
- [Privacy and redaction](https://github.com/ccosnean/flutter_dev_rig/blob/main/docs/privacy.md)
- [Report an issue](https://github.com/ccosnean/flutter_dev_rig/issues)

This is a preview release, so the API may change. MIT licensed.

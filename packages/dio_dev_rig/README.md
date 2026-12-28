# dio_dev_rig

A [Dio](https://pub.dev/packages/dio) interceptor that records requests, responses and errors for Dev Rig,
without changing them.

It's part of Dev Rig. Start with [flutter_dev_rig](https://pub.dev/packages/flutter_dev_rig), which has the
complete setup example. This package records traffic;
[network_dev_rig](https://pub.dev/packages/network_dev_rig) shows it.

## Install

```sh
flutter pub add dio flutter_dev_rig network_dev_rig dio_dev_rig
```

## Use

```dart
final session = NetworkSession(captureEnabled: true);
final dio = Dio();

if (devRigEnabled) {
  dio.interceptors.add(DevRigDioInterceptor(session: session));
}
```

`devRigEnabled` and `NetworkSession` come from
[flutter_dev_rig](https://pub.dev/packages/flutter_dev_rig). Add the interceptor after any that modify
requests, so it records what they changed. Your app owns and closes both Dio and the
session.

This package doesn't need Flutter. In a pure Dart project, use it with
[dev_rig_core](https://pub.dev/packages/dev_rig_core), which provides `NetworkSession`.

## What it records

- URL, method, status, headers, query, duration, and text or JSON bodies within the
  session's size limits.
- Credentials are redacted by default. `RedactionPolicy.none()` on the session keeps
  them, along with error messages.
- File, binary and stream content is left out, and streams are never consumed.

It doesn't retry requests or write to `RequestOptions.extra`.

## Limits

- Later interceptors that clone `RequestOptions` or stop the remaining callbacks can
  hide traffic, as can using one options object for several requests at once.
- Redirect hops aren't recorded separately.
- In browsers, CORS limits which headers are visible.
- `observerErrorCount` counts the interceptor's own internal failures.

## The Dev Rig packages

| Package | What it does |
| --- | --- |
| [flutter_dev_rig](https://pub.dev/packages/flutter_dev_rig) | The main package: build switch and theme. Start here. |
| [network_dev_rig](https://pub.dev/packages/network_dev_rig) | The network inspector screen, JSON explorer and JWT decoding. |
| **dio_dev_rig** (this package) | Records the traffic of a Dio client. |
| [dev_rig_core](https://pub.dev/packages/dev_rig_core) | Shared pure Dart base: session, redaction and export. Installed for you. |

## More

- [Full guide and showcase app](https://github.com/ccosnean/flutter_dev_rig#readme)
- [Privacy and redaction](https://github.com/ccosnean/flutter_dev_rig/blob/main/docs/privacy.md)
- [Report an issue](https://github.com/ccosnean/flutter_dev_rig/issues)

This is a preview release, so the API may change. MIT licensed.

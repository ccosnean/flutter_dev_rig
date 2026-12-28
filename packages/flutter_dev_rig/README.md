# flutter_dev_rig

The main Dev Rig package, which every Flutter app using Dev Rig adds. It re-exports
the `dev_rig_core` base and provides:

- `devRigEnabled`: a compile-time constant that is on in debug and profile builds and
  off in release builds. Override it with `--dart-define=DEV_RIG=true` or `false`.
- `DevRigTheme.light()` and `DevRigTheme.dark()`: optional ready-made themes.

```dart
if (devRigEnabled) {
  dio.interceptors.add(DevRigDioInterceptor(session: session));
}
```

Keep Dev Rig code inside `if (devRigEnabled) { … }` or `devRigEnabled ? … : …`, so the
compiler can drop it from production builds.

The in-app menu, the gesture that opens it and tool registration aren't built yet.
Add tools as separate packages, such as `network_dev_rig`.

See the [repository README](https://github.com/ccosnean/flutter_dev_rig#readme) for setup. This is a preview release; the
API may change. MIT licensed. See [LICENSE](LICENSE).

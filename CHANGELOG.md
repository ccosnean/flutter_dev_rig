# Changelog

## Unreleased

- **Breaking:** Dev Rig is now off unless you pass `--dart-define=DEV_RIG=true`, in debug
  and profile builds too.
- `DevRig` wraps your app and `DevRig.attachDio` records a Dio client. No
  `if (devRigEnabled)` guards are needed: without the flag they do nothing and the
  compiler drops the rest.
- A page with a button per tool. Add your own with `DevRigTool` and `DevRigTool.page`.
- Global triggers open Dev Rig from anywhere: `TwoFingerLongPress` and `RapidTaps`.
  Write your own with `GlobalTrigger` or `PointerTrigger`.

## 0.1.0-dev.1

- Dev Rig is now one package. `flutter_dev_rig` includes everything from
  `network_dev_rig`, `dio_dev_rig` and `dev_rig_core`, which are discontinued.
  To upgrade, remove those three and import only
  `package:flutter_dev_rig/flutter_dev_rig.dart`. Class names are unchanged.
- `package:flutter_dev_rig/headless.dart` has the parts that don't need Flutter. It
  replaces `package:network_dev_rig/analysis.dart` and `dev_rig_core`.
- Rewrote the README with a complete setup example.

## 0.1.0-dev.0 — inspector preview

- Renamed from AppNetwork to Dev Rig and split into `flutter_dev_rig`, `network_dev_rig`,
  `dio_dev_rig` and `dev_rig_core`. Public classes lost their `AppNetwork` prefix.
- `devRigEnabled` build flag, set with `--dart-define=DEV_RIG`, off in release builds.
- Dio 5.10 is supported as well as 5.11.
- Full-content capture via `RedactionPolicy.none()`; showcase and quickstart use it.
- Local JWT header/claims decoding from JSON values and Authorization headers,
  token timestamp interpretation, JWE header inspection and copy actions.
- Pretty JSON opens fully expanded with quoted keys, braces/brackets, commas and
  lazy rows; selection and collapse are separate interactions.

- Dart pub workspace and offline/real-local-HTTP showcase.
- Immutable versioned events, bounded opt-in session store and coalesced updates.
- Non-invasive Dio capture with parallel correlation, HTTP/transport failure
  separation, cancellation/timeout handling and pre-retention redaction.
- Responsive light/dark inspector, details, timing and live session controls.
- Bounded JSON explorer with lazy rows, search/reveal, path/copy and keyboard actions.
- Safe JWT classification, epoch/date/URL/UUID/Base64 recognizers.
- Composable filters, explicit endpoint normalization, path hierarchy and
  sanitized JSON/POSIX cURL workflows.
- Unit/widget tests, real HTTP smoke, fresh-consumer check, renderer screenshots,
  quality script and CI configuration.

Released under the MIT license. Source stacks, DevTools, stubbing and contracts are
not included.

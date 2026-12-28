# Changelog

## Unreleased

- Rewrote the package READMEs with a clearer description, a complete setup example and
  links between the packages.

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

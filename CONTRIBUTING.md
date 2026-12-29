# Contributing

Read docs/PROGRESS.md for the current scope and docs/architecture.md for the package
boundaries.

Keep `lib/src/core` independent of Flutter and Dio, and keep Dio inside `lib/src/dio`.
Run `bash tools/check.sh`: format check, layer guard, static analysis, unit and widget
tests, and release web builds with Dev Rig off and on. Commit both lockfiles, not caches or build output.

New tools go in their own folder under `lib/src` and are exported from
`lib/flutter_dev_rig.dart`; list the folder in `tools/check_boundaries.dart`. Prefer plain
Dart. Native plugin code and assets aren't tree-shaken, so every app that uses Dev Rig
ships them to its users. `package_info_plus` is the one exception so far, because it's
tiny and many apps already have it.

Use synthetic credentials only. Tests should prove non-interference and prevent
secrets in retained snapshots, search, JSON, cURL and clipboard. The real HTTP smoke
script requires `dart run tools/demo_server.dart`, then
`(cd example && dart run tool/http_smoke.dart)`.

Use `--full` on the smoke script to verify full-content capture and export.

The pictures in `screenshots/` are shown on pub.dev and in the README. Take them again
from the example app on an iOS simulator when a page changes:

```sh
bash tools/take_screenshots.sh
```

The ones in `docs/images` are rendered by a test instead:

```sh
cd example
DEV_RIG_FLUTTER_ROOT=/path/to/flutter flutter test --dart-define=DEV_RIG=true tool/capture_screenshots_test.dart
```

This explicit renderer tool is outside the default suite. It uses SDK Roboto fonts
and the locally installed Menlo font when available, and does not pretend to be a manual
browser/device check. Review the images before committing them. Record any unrun native/browser checks in PROGRESS.md.

SDK upgrades should update the CI pin, constraints/lockfile and test results together.
CI runs `tools/check.sh` on pull requests and pushes to main. Contributions are accepted
under the [MIT license](LICENSE).

## Releasing

Describe the changes under `## Unreleased` at the top of CHANGELOG.md and commit them,
then run from main:

```sh
dart run tools/release.dart 0.2.0
git push --atomic origin main v0.2.0
```

The script updates the version and changelog, then commits and tags. Pushing the tag
runs the tests, publishes to pub.dev and creates the GitHub release. A failed release
can be re-run safely.

Automated publishing has to be enabled once in the package's pub.dev Admin tab, with
repository `ccosnean/flutter_dev_rig` and tag pattern `v{{version}}`.

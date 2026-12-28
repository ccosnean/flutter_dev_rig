# Contributing

Read docs/PROGRESS.md for the current scope and docs/architecture.md for the package
boundaries.

Keep `dev_rig_core` independent of Flutter and Dio, keep Dio inside `dio_dev_rig`, and never
import another package's src tree. Run `bash tools/check.sh`: workspace resolution,
format check, package-boundary guard, static analysis, unit and widget tests, and web
compilation. Commit the shared root lockfile, not caches or build output.

To add a package, create `packages/<area>_dev_rig` with `resolution: workspace`, then
list it in the root pubspec, `tools/check.sh`, `tools/check_boundaries.dart` and
`tools/check_package_names.sh`.

Use synthetic credentials only. Tests should prove non-interference and prevent
secrets in retained snapshots, search, JSON, cURL and clipboard. The real HTTP smoke
script requires `dart run tools/demo_server.dart`, then
`dart run example/showcase/tool/http_smoke.dart`.

Use `--full` on the smoke script to verify full-content capture and export.

Documentation screenshots can be regenerated from the actual showcase with:

```sh
cd example/showcase
DEV_RIG_FLUTTER_ROOT=/path/to/flutter flutter test tool/capture_screenshots_test.dart
```

This explicit renderer tool is outside the default suite. It uses SDK Roboto fonts
and the locally installed Menlo font when available, writes five PNGs to docs/images,
and does not pretend to be a manual browser/device check. Review the images before
committing them. Record any unrun native/browser checks in PROGRESS.md.

SDK upgrades should update the CI pin, constraints/lockfile and test results together.
CI runs `tools/check.sh` on pull requests and pushes to main. Contributions are accepted
under the [MIT license](LICENSE).

## Releasing

All packages share one version. Describe the changes under `## Unreleased` at the top
of CHANGELOG.md and commit them, then run from main:

```sh
dart run tools/release.dart 0.2.0
git push --atomic origin main v0.2.0
```

The script updates versions and changelogs, then commits and tags. Pushing the tag runs
the tests, publishes every package to pub.dev and creates the GitHub release. If a
release fails partway, re-run it: published packages are skipped.

Each package needs automated publishing enabled once in its pub.dev Admin tab, with
repository `ccosnean/flutter_dev_rig` and tag pattern `v{{version}}`. A new package's
first version has to be published by hand with `dart pub publish`. Also add new
packages to `tools/release.dart` and `.github/workflows/release.yml`.

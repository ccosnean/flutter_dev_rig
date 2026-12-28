# Contributing

Read APPNETWORK_CODEX_PLAN.md and docs/PROGRESS.md. Work within the operator's
approved milestones. The inspector covers M1–M5; source stacks, DevTools, simulation
and contracts need separate scope decisions.

Keep core independent of Flutter/Dio, Flutter independent of Dio, and public imports
out of other packages' src trees. Run `bash tools/check.sh`: workspace resolution,
format check, package-boundary guard, static analysis, core/Dio tests, Flutter/widget
tests and web compilation. Commit the shared root lockfile, not caches/build output.

Use synthetic credentials only. Tests should prove non-interference and prevent
secrets in retained snapshots, search, JSON, cURL and clipboard. The real HTTP smoke
script requires `dart run tools/demo_server.dart`, then
`dart run example/showcase/tool/http_smoke.dart`.

Use `--full` on the smoke script to verify full-content capture and export.

Documentation screenshots can be regenerated from the actual showcase with:

```sh
cd example/showcase
APPNETWORK_FLUTTER_ROOT=/path/to/flutter flutter test tool/capture_screenshots_test.dart
```

This explicit renderer tool is outside the default suite. It uses SDK Roboto fonts
and the locally installed Menlo font when available, writes five PNGs to docs/images,
and does not pretend to be a manual browser/device check. Review the images before
committing them. Record any unrun native/browser checks in PROGRESS.md.

SDK upgrades should update the CI pin, constraints/lockfile and test results together.
CI configuration is checked in but hosted execution requires a Git remote. Public
naming and license terms must be approved before publishing or accepting external
contributions under a public license.

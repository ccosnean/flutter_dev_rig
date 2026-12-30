# Dev Rig progress

## Current update — mocked responses

Requests can be answered with a mock instead of being sent. It starts from a captured request,
covers its endpoint, and works once or until it's switched off. See
[the architecture notes](architecture.md) for how it goes through Dio.

The first editor had the whole body in one text field. On a real body of 4,347 lines that
took seconds per key in a debug build, so the selected part is edited between its neighbors
now. Mocks are saved on the device, and can ask for the same query or request body.

Taps used to add to the selection, on touch screens only. Now a tap selects one row
everywhere, and holding a row starts selecting several.

Headers of a mock are rows as well, edited by name and value or as text.

Dev Rig opens as a sheet that can be dragged down, and lists its tools instead of showing a grid.

Mocks can't delay a response or simulate a lost connection yet.

## Build info, a demo session and header decoders

Headers and query parameters now go through the same recognizer as bodies, with decoders
for credentials, cookies, challenges, traces, links, digests and more. One sheet shows
every decoded value and replaces the JWT and Base64 dialogs.

`BuildInfoTool` is the second built-in tool. It uses `package_info_plus`, the first plugin
Dev Rig depends on; see [the architecture notes](architecture.md) for what that costs.

The example app has a Play demo button of its own; Dev Rig itself only lists working
tools. The app and the showcase share one simulated session of 27 calls that covers every
status, body kind and decoder. It replaced 18 near-identical records, and showed three
display bugs right away, now fixed: wrapped JSON lines could lose their last line, long
methods were cut off, and groups with only pending calls had a wrong average.

Checked on an iOS simulator with the real plugin: the example app, the five-tap trigger,
the demo, decoding and Build info. Checked the same way on an Android 16 emulator, in
debug and release mode, along with two fingers, the back button and gesture, the
keyboard and a real request. Not checked on a physical phone.

The Android run found that the search fields didn't get the focus when they opened, on
every platform. The tests had missed it because `enterText` focuses a field by itself.

On Android, Build info shows the system's build ID, not a version such as "Android 16".

pub.dev takes off 10 points because Flutter 3.50 deprecates the built-in Material library
in favor of `material_ui`. Moving to it needs a newer minimum Flutter version.

## Both inspector pages built around scrolling

The traffic list got the same treatment as the details below: one scroll view with a
small title bar, and a floating bar for search, filters and views. Status filters moved
into the filter sheet, and filters accept several values. The gap at 2× text on short
screens is closed.

## Request details built around scrolling and selection

The summary collapses, tabs swipe, and rows are selected instead of carrying small
buttons. See [the interaction notes](ux-spec.md) for the details. JSON line positions are
computed once, so scrolling costs the same anywhere in a body of 50,000 lines.

## DevRig wrapper, tools page and global triggers

`DevRig` wraps the app, opens a page of built-in and custom tools, and is dropped from
builds without `DEV_RIG=true`. Two-finger long press and rapid taps open it. Shake was
left out because its native code can't be tree-shaken.

Still to do: hands-on testing on an iPhone and an Android phone.

## One package

The four packages were merged into `flutter_dev_rig`, at the root of this repository.
The showcase moved from `example/showcase` to `example`. Sections below describe the
earlier layouts.

## Dev Rig packages (2026-12-28)

AppNetwork is now Dev Rig, released under the MIT license. Everything below this
section is history: it keeps the old names and licensing notes, and mentions a
planning document that isn't in this repository.

| Before | Now |
| --- | --- |
| `app_network_flutter` | `network_dev_rig`; its theme moved to `flutter_dev_rig` |
| `app_network_core` | `dev_rig_core`; its JSON, JWT, recognizer and query code moved to `network_dev_rig` |
| `app_network_dio` | `dio_dev_rig` |
| — | `flutter_dev_rig`: build flag and theme, re-exports `dev_rig_core` |
| `AppNetworkInspector` | `NetworkInspectorScreen` |
| `AppNetworkDioInterceptor` | `DevRigDioInterceptor` |
| `AppNetworkTheme` | `DevRigTheme` |
| `AppNetworkSession` | `NetworkSession` |
| `AppNetworkRequestDetails` | `NetworkRequestDetails` |
| `AppNetworkSessionSummary` | `NetworkSessionSummary` |

Checked on Flutter 3.47.9 / Dart 3.13.7, macOS arm64:

- Analysis is clean and all 94 tests pass: 36 `dev_rig_core`, 22 `dio_dev_rig`,
  1 `flutter_dev_rig`, 33 `network_dev_rig`, 2 showcase. One more `flutter_dev_rig`
  test runs only when `DEV_RIG` is set, and passes with it off.
- The real HTTP smoke test passes with redacted and full content, 28 requests each.
- A separate app using the README recipe with Dio pinned to 5.10.0 resolves, passes
  its widget test and builds for web.
- Its default release web build contains none of the packages' text; the same build
  with `DEV_RIG=true` does. This hasn't been checked on Android or iOS yet.
- Screenshots were regenerated.

Next, for the first version:

1. The in-app menu, the gesture that opens it, and a way for apps to add their own tools.
2. The network inspector registered as a tool in that menu.
3. Android and iOS runners for the showcase, and the same release check on them.
4. Hands-on testing on an iPhone and an Android phone.


## Current update — full-content inspection and pretty JSON

The user's follow-up supersedes the blueprint's mandatory-redaction and protected-
JWT-only requirements for this local inspector. The showcase now explicitly uses
`RedactionPolicy.none()`. The package retains redacted defaults for existing callers;
the README quickstart shows how to enable full-content capture in another app.

- Header/query/body credentials, token values and ordinary text remain visible.
  Capture, body/URL recognition, copy and JSON/cURL export use the same policy.
  Existing size/node/depth/retention limits and stream non-consumption remain.
- JWT actions in JSON and Authorization headers decode header/claims locally,
  show `iat`/`nbf`/`exp` in UTC/local time, and copy decoded sections. The view
  explicitly marks the signature as unverified. JWE shows only the protected
  header; encrypted claims require a key and decryption is not implemented.
- JSON opens fully expanded and uses pretty-print syntax: quoted property names,
  braces, brackets, commas, indentation and type colors. Long values wrap by
  default. Selecting a line does not collapse it; chevrons provide explicit folding.
  Search, path/subtree copying and keyboard navigation remain available.
- Large JSON keeps lazy rows, including closing punctuation. Tests verify search
  reaches the last item with both short rows and long wrapped values.
- Sample JWTs contain synthetic header/claims/timestamps so the feature can be
  tested from Request → Headers → Decode JWT or from a body token action.

Validation: `bash tools/check.sh` passed with **91 tests** (49 core, 22 Dio,
18 Flutter, 2 showcase), clean analyzers and a successful web build. The real HTTP
smoke tool now supports `--full`; both full-content and redacted runs passed,
**28 requests each**. The explicit renderer capture tool passed and refreshed
screenshots, including [JWT details](../screenshots/jwt.png). Browser automation
remains unavailable; no new manual browser/device check is claimed.

The following M1–M6 report is the historical delivery before this requested change.
Its mandatory-redaction/JWT restrictions and test counts describe that version.

## Inspector delivery — M1 through M6

Updated 2026-10-24 (Europe/Chisinau). The user authorized continuing through the
inspector milestones in one run, superseding the blueprint's individual stop
prompts. M1–M5 are implemented; M6 automated verification and documentation are
complete. Browser/device manual validation remains outstanding. Ready for local
inspector testing; publication remains blocked. The original plan is unchanged.

### Delivered

- **M1:** Dio observation, private request correlation, concurrent requests,
  HTTP-response/transport-error separation, cancellation and timeout handling.
  Mandatory pre-retention credential redaction, bounded previews, honest
  binary/stream/multipart metadata, and isolated observer errors.
- **M2:** Adaptive light/dark inspector, resizable desktop panes, mobile routes,
  request/response/overview/timing details, capture controls, real and synthetic
  showcase traffic. Long paths retain their suffix and expose sanitized URL
  tooltips. Large text wraps metadata and status labels.
- **M3:** Bounded JSON index and lazy rows, expand/collapse, search and reveal,
  keyboard navigation, wrapping, path bar and tested JSONPath/Pointer copy.
- **M4:** Conservative date/epoch/URL/UUID/Base64 recognition and explicit safe
  preview actions. JWT-like values retain a type marker only, never claims.
- **M5:** Composable status/method/host/text/body filters, selectable slow cutoff,
  explicit endpoint rules, origin/path/method/call hierarchy, sanitized JSON
  export and POSIX cURL copy. All projections use the same bounded event store.
- **M6:** Fresh consumer installation, real HTTP smoke, performance measurements,
  accessibility regression tests, renderer captures, quickstart and package
  documentation, changelog, contribution guidance and local CI-equivalent gate.

### Verification

Toolchain: Flutter **3.47.5**, Dart **3.13.4**, macOS arm64. Verification used the
sandbox-compatible temporary SDK/cache clone described in the historical M0 log.

| Check | Result |
| --- | --- |
| `bash tools/check.sh` | Passed: dependency resolution, formatting (36 Dart files), boundaries, all analyzers, tests and web build |
| Core `dart test` | **43 passed** |
| Dio `dart test` | **21 passed** |
| Flutter `flutter test --no-pub` | **13 passed** |
| Showcase `flutter test --no-pub` | **2 passed** |
| `flutter build web --no-pub` | Passed; Wasm dry run also compiled, not runtime-tested |
| `dart run example/showcase/tool/http_smoke.dart` | **28 real HTTP requests passed**, including 20 concurrent calls, redirect, 422/503, large/binary bodies, cancellation, receive timeout and redaction |
| Separate fresh Flutter consumer | Local path dependencies resolved offline, analysis clean, **1 widget test passed** |
| Showcase renderer capture tool | **1 capture test passed**, four PNGs rendered from actual widgets with SDK fonts |
| Local showcase and API | HTTP 200 on ports 8888 and 6061 |

The default suites contain **79 tests**. Regression coverage includes mutable
input isolation, exact Dio success/error propagation, observer failure isolation,
non-consumed streams, multipart safety, redaction across nested data and export,
retention/eviction/lifecycle, bounded deep/large JSON, conservative grouping,
clipboard and keyboard behavior, narrow layout, and 2× accessibility text.

Fresh-consumer installation exposed an unpublished dependency constraint: path
consumers need an `app_network_core` dependency override. README contains the
recipe that was actually tested. No hosted package installation is claimed.

Quality checks caught and fixed malformed-query reconstruction (a stray `?`),
JSON integer-list classification with declared JSON content type, scalar/JWT-marker
round trips, form/multipart second-pass handling, narrow-screen overflows, stale
filter options after clear, and pending debounce callbacks after reset.

### Performance evidence

One local Dart VM run of `example/showcase/tool/benchmark.dart` measured:

| Workload | Observed result |
| --- | --- |
| Capture and sanitize 1,200 synthetic operations | 213 ms total |
| Accounted retention for that workload | 5,420,516 bytes |
| Combined filter/endpoint/path projections | 6,605 µs |
| Exactly 1 MiB JSON index | 2,733 µs; two nodes with one large scalar field |

These are local observations, not performance guarantees or browser frame-rate
measurements. The 1 MiB case is a large scalar, not a worst-case deep tree. Separate
unit tests exercise 5,000 nested objects and depth limits; a widget test verifies
1,500-item lazy rendering and search to the final item. The showcase offers an
**Add 1,200 synthetic records** action for interactive scrolling/search checks.

### Screenshots and manual checks

From the example app on an iOS simulator, by `tools/take_screenshots.sh`: the
[overview](../screenshots/overview.webp) and the pictures next to it.

Reviewed actual Flutter renderer captures:

- [Desktop, dark](images/inspector-desktop-dark.png)
- [Desktop, light](images/inspector-desktop-light.png)
- [Phone, endpoints](images/inspector-mobile-endpoints.png)
- [Phone, detail](images/inspector-mobile-detail.png)
- [Phone, selection](images/inspector-mobile-selection.png)

The browser automation surface reported `Browser is not available: chrome`.
Consequently no browser clicking, manual browser clipboard, device/simulator,
native runner, touch scrolling or screen-reader check is claimed. Renderer
screenshots and widget tests are not substitutes for those checks. Only the web
runner is checked in. The screenshots are documentation artifacts, not golden
baseline assertions.

### Release blockers and known limits

- Run the plan's manual smoke matrix in a browser and on a target phone/device;
  check touch/keyboard, real clipboard, CORS, 1,200-record scrolling and large-text
  behavior with the intended host app's theme.
- Confirm package names and final license before publishing. Names are provisional,
  MIT is only a proposal, and every package retains `publish_to: none`.
- Hosted CI has not run: this folder has no Git repository or remote. Its configured
  checks passed locally; no commit, tag or release was created.
- Only the locked Flutter 3.47.5 / Dart 3.13.4 / Dio 5.11.1 set was tested.
- Retained byte accounting estimates model cost; it does not measure VM heap,
  transient allocations, or snapshots held by callers. Browsers constrain visible
  headers and redirects; redirect hops are not separate attempts.
- Redaction recognizes credential keys and patterns, not all personal/business
  data or unknown secret fields. Unstructured text is omitted by default; explicit
  opt-in has weaker guarantees. Review exports before sharing.

M7+ source stacks, DevTools, stubbing, contracts and QA engines are outside this
inspector delivery. The next step is hands-on testing of this inspector and
addressing observed issues, then completing release prerequisites if requested.

## Historical M0 log

The following describes the earlier foundation milestone, not current limitations.

## M0 — repository foundation

**Status: complete. M1 has not started.**

Started 2026-10-23; implementation and verification continued on 2026-10-24
(Europe/Chisinau). Scope inferred from the request to begin the blueprint in a
directory containing only `APPNETWORK_CODEX_PLAN.md`. No existing source, Git
repository or graphify graph was present. The supplied plan is unchanged.

### Decisions and delivered scope

- Dart pub workspace: three packages and one web-enabled showcase shell.
- Pure immutable event model, separate operation/attempt identity, UTC times,
  monotonic elapsed durations, header copies and bounded preview values.
- Opt-in session store with stable sequences, immutable ordered reads, coalesced
  notifications, FIFO count/estimated-byte retention, pause/resume/clear/close.
- Portable v1 wire envelope with validation and round-trip tests.
- Read-only Flutter summary and explicitly synthetic offline showcase controls.
- Root quality script, dependency boundary guard, CI definition, naming-check
  utility, documentation and an unapproved MIT proposal.

No M1 interception or automatic redaction, M2 inspector, recognizers, stubbing,
source stacks, DevTools, publishing or release tagging was implemented. Dio is a
dependency boundary only. Its public barrel is imported by the showcase and
reports capture unavailable; it has no runtime behavior requiring unit tests yet.

The public model/store's M0 trust boundary is synthetic or pre-sanitized data.
`toJson()` is structural serialization, not a privacy-safe export pipeline. Live
capture is intentionally absent until M1 adds sanitization before retention.

### Toolchain and verification

Installed stable SDK: Flutter **3.47.5**, framework `6a19cca564`, Dart **3.13.4**,
DevTools **2.60.0**, macOS arm64. CI pins Flutter 3.47.5. Package lower bounds use
Dart 3.13 and Flutter 3.47; compatibility with older SDKs is not claimed.

Initial `flutter --version` failed because the sandbox prohibits SDK cache writes
under the user's FVM installation. Verification uses an APFS copy-on-write clone
of that installed SDK and the existing pub cache under `/private/tmp`, with
`FLUTTER_SUPPRESS_ANALYTICS=true`, `DASH__SUPPRESS_ANALYTICS=true`, and a temporary
`XDG_CONFIG_HOME` for Flutter's tool-state file. The original
SDK, cache and user settings are untouched. Temporary absolute paths are not
committed into source or the lockfile.

Final `bash tools/check.sh` run: **exit 0**. All checks below ran using the
temporary SDK/cache environment:

| Command / working directory | Result |
| --- | --- |
| `flutter --version`, `dart --version` | Flutter 3.47.5 / Dart 3.13.4 verified |
| `flutter pub get --offline` (root, first resolution) | Passed using the cloned package cache |
| `flutter pub get` (root, final quality script) | Passed; root lockfile generated and retained |
| `dart format --output=none --set-exit-if-changed packages example tools` | 16 files; 0 changes |
| `dart analyze --fatal-infos tools` | No issues |
| `dart run tools/check_boundaries.dart` | Package boundaries valid |
| `dart analyze --fatal-infos` in core and Dio | No issues in either package |
| `dart test` in core | 24 tests passed |
| `flutter analyze --no-pub` in Flutter package and showcase | No issues in either package |
| `flutter test --no-pub` in Flutter package | 2 widget tests passed |
| `flutter test --no-pub` in showcase | 2 widget tests passed |
| `flutter build web --no-pub` in showcase | Passed; `example/showcase/build/web` generated |
| `dart analyze --fatal-infos` (additional root check) | No issues |
| `bash -n tools/check.sh tools/check_package_names.sh` | Passed |

The final run covered **28 tests**: opt-in recording, 20 overlapping operations
completed in reverse order, stable ordering/identity, response vs transport failure,
cancellation, pause during a pending request, clear/eviction and late completion,
byte/record limits, UTF-8 body caps, deep header/list immutability, coalesced changes,
closure, invalid completion, clock rollback, wire round trips/rejection, widget
session switching, fixture controls and a 320-pixel viewport at 2× text scale.

The web compiler's Wasm dry run also succeeded. This is compilation evidence, not
a browser or Wasm runtime test. Native builds, device integration, manual visual
QA and golden screenshots were not run. The Dio package has no adapter tests
because it has no adapter implementation in M0.

Initial analysis found two core informational lints; both were fixed. The quality
script now makes Dart informational lints fatal. The first web build reported a
missing Cupertino font; the showcase now includes the icon dependency from the
installed Flutter app template (resolved to 1.0.9). The final build has no missing
font warning. Pub reports newer dependency releases outside the resolved set;
this milestone retains the tested SDK-compatible lockfile.

For the sandbox-specific run, the temporary SDK location is recorded in
`/private/tmp/appnetwork-sdk-path`. The executed environment was equivalent to:

```sh
task_sdk_dir=$(cat /private/tmp/appnetwork-sdk-path)
export PATH="$task_sdk_dir/flutter/bin:$PATH"
export PUB_CACHE="$task_sdk_dir/pub-cache"
export XDG_CONFIG_HOME="$task_sdk_dir/config"
export FLUTTER_SUPPRESS_ANALYTICS=true DASH__SUPPRESS_ANALYTICS=true
bash tools/check.sh
```

The temporary paths are local verification artifacts, not project requirements.
Outside this sandbox, use the installed SDK and run `bash tools/check.sh` normally.
No Git repository was initialized, hosted CI executed, package-name/trademark
clearance claimed, license finalized or publication attempted.

### Remaining limitations

- Byte accounting estimates retained payload cost; it is not exact VM heap usage.
  External snapshot holders and transient serialization are outside that bound.
- Real-traffic privacy and non-interference acceptance criteria belong to M1.
- Only a web runner is checked in. Native/device/manual visual QA is not yet run.
- No final public license or naming clearance. All packages are unpublishable.
- CI configuration is supplied; hosted execution requires a Git repository/remote.

### Next milestone

```text
Read APPNETWORK_CODEX_PLAN.md and docs/PROGRESS.md. Implement M1 only. Build a non-invasive Dio capture adapter connected to core with correct lifecycle/correlation, strict safe redaction, bounded body previews, and portable export. Write tests for concurrent operations and Dio failures. No UI work beyond what verifies integration. Run all relevant checks and update docs/PROGRESS.md. Stop.
```

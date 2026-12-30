# Changelog

## Unreleased

- **Mock responses:** open a request, tap **Mock**, and the next request to that endpoint,
  or every one, gets the status, headers and body you choose. Nothing is sent to the server.
  In code, use `NetworkSession.mocks` with `ResponseMock`. Mocks are saved on the device;
  `DevRig.useSession(…, keepMocks: false)` turns that off.
- **Edit in place:** values by type, blocks or several lines as colored JSON, and headers by
  name and value or as text.
- **Choose what a mock answers:** the same method, host and path, and if you want the same
  query or request body.
- **A sheet over your app:** Dev Rig leaves the app visible at the top, and closes when you drag
  it down by the handle or the title. The tools are a list, with the version of Dev Rig below.
- **Selecting rows:** a tap now replaces the selection instead of adding to it. Hold a row to
  select several.
- Exported recordings say `"origin": "mock"` for mocked requests. Earlier versions can't
  read those recordings.

## 0.1.0

The first stable version. The code is the same as in 0.1.0-dev.3.

- **Network:** every Dio request, with search, filters, JSON you can explore, decoded
  tokens, cookies and other headers, and copying as cURL.
- **Build info:** which build is installed and what it runs on.
- **Your own tools:** a button with a callback, or a page.
- Open it by holding two fingers on the screen or tapping five times fast, or with a
  trigger of your own.
- Without `--dart-define=DEV_RIG=true`, the compiler drops its Dart code from your app.

Coming from a dev version? The entries below list the breaking changes.

## 0.1.0-dev.3

- **Search** and **Find** open the keyboard right away. They needed a second tap.
- Ctrl/Cmd+F puts the cursor in the field, also when a line is selected, and keeps
  working after a search is closed.

## 0.1.0-dev.2

**Breaking**

- Dev Rig is off unless you pass `--dart-define=DEV_RIG=true`, in debug and profile builds
  too. You can remove `if (devRigEnabled)` guards: without the flag nothing runs, and the
  compiler drops the rest.
- `TrafficQuery` takes sets: `statuses`, `methods` and `hosts` replace `status`, `method`
  and `host`, and `StatusFilter.all` is an empty set. `TrafficView.chronology` is now
  `timeline`, `TrafficGroup.label` is split into `method`, `origin` and `path`, and
  `buildPathTree` no longer has a level for the method.
- `RecognizedKind` has more values.

**Dev Rig in your app**

- `DevRig` wraps your app and `DevRig.attachDio` records a Dio client.
- Global triggers open it from anywhere: hold two fingers (`TwoFingerLongPress`) or tap
  five times fast (`RapidTaps`). Write your own with `GlobalTrigger` or `PointerTrigger`.
- It opens on a page with a button per tool. Add yours with `DevRigTool` and
  `DevRigTool.page`.

**Build info**

- The new `BuildInfoTool` shows the installed version, build, device, screen and bundle,
  plus rows of your own. It's on by default and adds the `package_info_plus` plugin.

**Network**

- The list and the details each scroll as one page. Search, filters and views moved into a
  floating bar, the summary collapses, and you can swipe between tabs. The list keeps its
  place while requests arrive.
- Filter by several statuses, methods and hosts at once.
- Tap headers or JSON lines to select them, or hold and drag over a range. Tapping an
  object selects all of it. The floating bar copies or decodes the selection.
- Headers and query parameters are decoded like bodies: `Basic` credentials, cookies,
  challenges, AWS signatures, traces, links, digests, HTTP dates, cache lifetimes and
  more. So are URLs, query strings, escaped text, JSON in strings and unpadded Base64.
- Decoded values open in a sheet with the same rows and actions as a body, so values
  inside them can be decoded too.
- `recognizeHeader` is new, and `RecognizedValue` has `reading`, `action` and `decode`.

**Example**

- Play demo runs a simulated shopping session with every kind of value Dev Rig can decode.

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

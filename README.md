# Dev Rig

Developer tools for Flutter apps, starting with a network inspector for Dio:
capture traffic, inspect nested JSON, find failures and slow calls, decode JWTs,
and copy captured records into a bug report.

**Preview.** The inspector works. The in-app menu that will open it
isn't built yet, so for now your app opens the inspector screen itself. See
[PROGRESS](docs/PROGRESS.md) for what's checked and what's next.

![Dev Rig desktop inspector](docs/images/inspector-desktop-dark.png)

Screenshots are rendered from the actual showcase widgets with Flutter's test
renderer and SDK fonts. They are not browser or device screenshots.

## Try the showcase

Use Flutter **3.47.9** / Dart **3.13.7** (the tested stable toolchain):

```sh
flutter pub get
cd example/showcase
flutter run -d chrome
```

It opens with 18 explicitly synthetic records and redaction disabled. Select a
request to inspect it. JSON opens fully expanded, formatted with quoted keys,
braces, brackets and commas. Long values wrap by default. Use the JWT action beside a token, or **Request →
Headers → Decode JWT**, to inspect headers, claims and timestamps locally.
The science/flask menu loads more sample traffic or 1,200 records for a stress
check. The sun/moon button changes theme; Pause and the session menu control
recording, clearing and JSON export.

To inspect real local HTTP traffic, run this from another terminal at the repo
root:

```sh
dart run tools/demo_server.dart
```

Then choose **Showcase traffic → Run real local HTTP requests**. The local API
listens on port 6061 and demonstrates JSON, HTTP 422/503, redirects, large/binary
bodies, a slow call and cancellation. **Run 20 parallel local requests** exercises
correlation. No external API account or credentials are needed. Synthetic records
are labeled `showcase-fixture`; real Dio captures are labeled `dio` in details.

The web runner is checked in. Native runners and physical-device checks are not
included. For another backend address, run with
`--dart-define=DEV_RIG_DEMO_URL=http://your-test-host:6061`.

## Use it in your Flutter app

```yaml
dependencies:
  dio: ^5.10.0
  dio_dev_rig: ^0.1.0-dev.0
  flutter_dev_rig: ^0.1.0-dev.0
  network_dev_rig: ^0.1.0-dev.0
```

```dart
import 'package:dio/dio.dart';
import 'package:dio_dev_rig/dio_dev_rig.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:network_dev_rig/network_dev_rig.dart';

final session = NetworkSession(
  captureEnabled: true,
  redactionPolicy: const RedactionPolicy.none(),
);
final dio = Dio();

// Once, at startup:
if (devRigEnabled) {
  dio.interceptors.add(DevRigDioInterceptor(session: session));
}

// From a button or gesture; no global navigator key is needed:
if (devRigEnabled) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => NetworkInspectorScreen(session: session),
  ));
}

// The owner closes these when its application/session scope ends.
// dio.close();
// session.close();
```

Append the capture interceptor after request-mutating interceptors when you want
to observe their changes. It uses private weak request identity; it does not write
into `RequestOptions.extra`, replace responses, consume streams, retry, or alter
Dio's error handling. Later interceptors that clone request options or short-circuit
remaining callbacks can limit what it observes. Redirect hops are not separate
attempts. Browser visibility is subject to CORS and browser header restrictions.

`NetworkSession()` starts with capture off, so pass `captureEnabled: true` as above.
The showcase deliberately enables capture in its isolated demonstration app.

### Keep it out of production

`devRigEnabled` is a compile-time constant: on in debug and profile builds, off in
release builds. To include Dev Rig in a release build, such as staging, pass
`--dart-define=DEV_RIG=true` or set it in your `--dart-define-from-file` file.

The compiler removes only code it can prove is unreachable, so keep every use
inside `if (devRigEnabled) { … }` or `devRigEnabled ? … : …`. The packages don't
check the flag for you: code outside those guards ships.

## Inspector workflows

- **Timeline:** newest first; pending, HTTP failures, transport errors and
  cancellation remain distinct. Desktop uses a resizable split; phones use normal
  route navigation. Selection survives updates and temporary filtering.
- **Details:** captured URL, method, status, headers, query, request/response body,
  failure category, known body size and measured overall duration. No guessed
  DNS/TLS timings or source-code attribution.
- **JSON:** fully expanded pretty JSON by default, optional collapse, search inside collapsed branches,
  reveal matches, path bar, wrapping, copy value/subtree/key/JSONPath/JSON Pointer.
  Arrow keys navigate a focused tree; Ctrl/Cmd+C copies its selected value.
- **Recognizers:** inspect date/epoch, URL, UUID and bounded Base64 JSON previews.
  JWT actions decode the header and claims locally, including `iat`, `nbf`, and
  `exp` timestamps. This does not verify signatures. Encrypted JWE values expose
  their header only; decryption requires a key and is not implemented. Recognition
  runs on visible rows.
- **Discovery:** combine status, method, host, adjustable slow-call and text filters. Body
  search is opt-in and uses captured previews. Endpoint groups preserve methods
  and origins; paths form an origin → segments → method → calls hierarchy.
- **Sharing:** copy cURL, record JSON or the session using its capture policy.
  Export previews are shortened for rendering; Copy JSON includes all retained
  records. Clipboard errors are reported. No automatic disk writes or uploads.

Endpoint normalization is explicit; numeric years and version segments are not
silently collapsed:

```dart
NetworkInspectorScreen(
  session: session,
  endpointRules: [
    EndpointRule(pattern: RegExp(r'^/users/[^/]+$'), template: '/users/:id'),
  ],
)
```

Use Ctrl/Cmd+F to focus traffic search and Alt+Up/Down to change desktop selection.
`DevRigTheme.light()` / `.dark()` are optional ready-made themes. The read-only
`NetworkSessionSummary` and `NetworkRequestDetails` widgets, plus
`JsonExplorer(text: capturedJson)`, are reusable independently of Dio.

## Privacy and limits

The showcase and quickstart use `RedactionPolicy.none()` so headers, query values,
body fields and token contents remain visible. Copy/export from the inspector uses
the same policy. Base64 previews also preserve decoded content in this mode.
Size, depth, node and retention limits still apply; streams are not consumed and
binary bodies remain metadata-only.

For redacted capture, omit the policy or supply `RedactionPolicy(...)`. This retains
the existing credential-key/pattern redaction before storage. Already-redacted
records cannot be restored: start a full-content session and capture traffic again.
Standalone formatters default to redacted output; pass
`policy: const RedactionPolicy.none()` for full-content JSON or cURL. Standalone
`NetworkRequestDetails` and `JsonExplorer` accept `redactionPolicy` as well.

For example, a redacted session with an additional private field:

```dart
final session = NetworkSession(
  captureEnabled: true,
  redactionPolicy: RedactionPolicy(
    additionalSensitiveKeys: ['employeeId', 'x-company-secret'],
  ),
  limits: SessionLimits(
    maxRecords: 500,
    maxBodyPreviewBytes: 256 * 1024,
    maxRetainedBytes: 16 * 1024 * 1024,
  ),
);
```

The 1 MiB per-body hard ceiling, depth/node caps and total budget prevent
unbounded retention. Oversized previews are omitted with reasons, not retained as
broken partial JSON. Byte accounting estimates retained cost (2 × UTF-8 serialized
size + 1 KiB per record), not exact Dart heap usage or temporary allocations.
FIFO eviction includes pending records; their late completions cannot resurrect
them. Pause stops new captures but lets accepted records finish. Clear removes
records without reusing IDs; close clears the store and completes notifications.

Key-based redaction is not a personal-data classifier: ordinary names, business
payloads, or secrets in unknown fields may remain. Configure your policy and
review exports before sharing. Explicit `allowUnstructuredText: true` enables
bounded pattern-scrubbed text, with weaker guarantees for arbitrary prose.
See [privacy](docs/privacy.md) for the exact boundaries.

## Packages and checks

| Package | Depends on | Responsibility |
| --- | --- | --- |
| [`flutter_dev_rig`](https://pub.dev/packages/flutter_dev_rig) | `dev_rig_core`, Flutter | The main package: build flag and theme. Re-exports `dev_rig_core` |
| [`network_dev_rig`](https://pub.dev/packages/network_dev_rig) | `flutter_dev_rig`, `dev_rig_core`, Flutter | Inspector, JSON explorer, JWT decoding, recognizers, filters and grouping |
| [`dio_dev_rig`](https://pub.dev/packages/dio_dev_rig) | `dev_rig_core`, Dio | Non-invasive traffic capture |
| [`dev_rig_core`](https://pub.dev/packages/dev_rig_core) | Dart SDK only | Models, sanitization, session store, recording format, JSON/cURL export |

New tools follow the same naming, such as `location_dev_rig`, and are added when
they're built. Command-line tools can import `package:network_dev_rig/analysis.dart`,
which doesn't need Flutter.

```sh
bash tools/check.sh
dart run example/showcase/tool/http_smoke.dart --full # requires local demo API
dart run example/showcase/tool/http_smoke.dart        # redacted policy check
```

The quality script checks formatting, boundaries, analyzers, unit/widget tests and
web compilation. [PROGRESS](docs/PROGRESS.md) lists exact results and remaining
manual checks. [Architecture](docs/architecture.md), [wire v1](docs/wire-format-v1.md),
[UX notes](docs/ux-spec.md), and [changelog](CHANGELOG.md) describe the implementation.

Stubbing, plugin and device simulation, contracts and DevTools are later work.

## License

[MIT](LICENSE). Copyright (c) 2026 Cristian Cosneanu,
[Another IT Company](https://anotherit.company).

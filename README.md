# AppNetwork

A Flutter network inspector for Dio: capture traffic, inspect nested JSON, find
failures and slow calls, decode JWTs, and copy captured records into a bug report.

**Inspector implementation complete through M5; M6 automated checks pass as
recorded in [PROGRESS](docs/PROGRESS.md). Ready for local testing, not published.**

![AppNetwork desktop inspector](docs/images/inspector-desktop-dark.png)

Screenshots are rendered from the actual showcase widgets with Flutter's test
renderer and SDK fonts. They are not browser or device screenshots.

## Try the showcase

Use Flutter **3.47.5** / Dart **3.13.4** (the tested stable toolchain):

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
`--dart-define=APPNETWORK_DEMO_URL=http://your-test-host:6061`.

## Use it in your Flutter app

These packages are unpublished. For a consumer app next to this checkout, use:

```yaml
dependencies:
  dio: ^5.11.1
  app_network_core:
    path: ../app_network/packages/app_network_core
  app_network_dio:
    path: ../app_network/packages/app_network_dio
  app_network_flutter:
    path: ../app_network/packages/app_network_flutter

dependency_overrides:
  app_network_core:
    path: ../app_network/packages/app_network_core
```

Adjust the paths for your layout. The override is needed outside this pub
workspace while the internal core dependency is unpublished. A fresh separate
Flutter app using this recipe was analyzed and widget-tested.

```dart
import 'package:app_network_core/app_network_core.dart';
import 'package:app_network_dio/app_network_dio.dart';
import 'package:app_network_flutter/app_network_flutter.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

final session = AppNetworkSession(
  captureEnabled: kDebugMode,
  redactionPolicy: const RedactionPolicy.none(),
);
final dio = Dio();
dio.interceptors.add(AppNetworkDioInterceptor(session: session));

// Open from your existing application; no global navigator key is needed.
Navigator.of(context).push(MaterialPageRoute<void>(
  builder: (_) => AppNetworkInspector(session: session),
));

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

`AppNetworkSession()` starts disabled. `kDebugMode` also excludes profile builds;
enable profile/test capture only through an explicit authorized build decision.
The showcase deliberately enables capture in its isolated demonstration app.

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
AppNetworkInspector(
  session: session,
  endpointRules: [
    EndpointRule(pattern: RegExp(r'^/users/[^/]+$'), template: '/users/:id'),
  ],
)
```

Use Ctrl/Cmd+F to focus traffic search and Alt+Up/Down to change desktop selection.
`AppNetworkTheme.light()` / `.dark()` are optional ready-made themes. The read-only
`AppNetworkSessionSummary` and `AppNetworkRequestDetails` widgets, plus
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
`AppNetworkRequestDetails` and `JsonExplorer` accept `redactionPolicy` as well.

For example, a redacted session with an additional private field:

```dart
final session = AppNetworkSession(
  captureEnabled: kDebugMode,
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

| Package | Dependencies | Responsibility |
| --- | --- | --- |
| `app_network_core` | Dart SDK only at runtime | Models, sanitization, store, queries, tree index, recognizers, formatters |
| `app_network_dio` | Core + Dio | Non-invasive traffic capture |
| `app_network_flutter` | Core + Flutter | Inspector, details, JSON widgets and themes |

```sh
bash tools/check.sh
dart run example/showcase/tool/http_smoke.dart --full # requires local demo API
dart run example/showcase/tool/http_smoke.dart        # redacted policy check
```

The quality script checks formatting, boundaries, analyzers, unit/widget tests and
web compilation. [PROGRESS](docs/PROGRESS.md) lists exact results and remaining
manual checks. [Architecture](docs/architecture.md), [wire v1](docs/wire-format-v1.md),
[UX notes](docs/ux-spec.md), and [changelog](CHANGELOG.md) describe the implementation.

Names remain provisional, every package uses `publish_to: none`, and MIT remains
an unapproved [license proposal](docs/LICENSE_PROPOSAL.md). No release was tagged
or published. Source stacks, DevTools, stubbing, contracts and QA scenario engines
are later milestones, outside this inspector implementation.

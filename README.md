# flutter_dev_rig

Developer tools that live inside your Flutter app and stay out of your production
builds.

The first tool is a network inspector: see every request your app makes, explore the
JSON, find failed and slow calls, decode JWTs, and copy a request as cURL, all on the
device you're testing on.

![Dev Rig network inspector showing sample requests](https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/docs/images/inspector-desktop-dark.png)

It's one package with one import. Whatever your app doesn't use is dropped from release
builds by the compiler.

## Install

```sh
flutter pub add flutter_dev_rig dio
```

## Use

```dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';

// Holds the captured requests in memory. Capture is off unless you enable it.
final session = NetworkSession(captureEnabled: true);
final dio = Dio();

void main() {
  if (devRigEnabled) {
    dio.interceptors.add(DevRigDioInterceptor(session: session));
  }
  runApp(const MaterialApp(home: HomePage()));
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => dio.get<Object?>('https://pub.dev/api/packages/dio'),
        child: const Text('Send a request'),
      ),
    ),
    floatingActionButton: devRigEnabled
        ? FloatingActionButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NetworkInspectorScreen(session: session),
              ),
            ),
            child: const Icon(Icons.bug_report),
          )
        : null,
  );
}
```

Send a request, then tap the bug button to inspect it. You choose how the inspector
opens; a built-in menu and gesture are planned but don't exist yet.

Credentials such as `Authorization` headers and tokens are redacted before they're
stored. To see the real values while debugging, create the session with
`redactionPolicy: const RedactionPolicy.none()`.

## Keep it out of production

Put every use of Dev Rig behind `if (devRigEnabled) { … }` or
`devRigEnabled ? … : …`, as above. The compiler can then drop the code from release
builds. Dev Rig doesn't check the switch for you: code outside those guards ships.

To include Dev Rig in a release build, such as staging:

```sh
flutter build apk --dart-define=DEV_RIG=true
```

## What Dio capture sees

Append the capture interceptor after request-mutating interceptors when you want
to observe their changes. It uses private weak request identity; it does not write
into `RequestOptions.extra`, replace responses, consume streams, retry, or alter
Dio's error handling. Later interceptors that clone request options or short-circuit
remaining callbacks can limit what it observes. Redirect hops are not separate
attempts. Browser visibility is subject to CORS and browser header restrictions.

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

With `RedactionPolicy.none()`, which the showcase uses, headers, query values,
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

## Try the showcase

Use Flutter **3.47.9** / Dart **3.13.7** (the tested stable toolchain):

```sh
cd example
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

## Without Flutter

Command-line scripts can import `package:flutter_dev_rig/headless.dart`. It has the
session, redaction, export, Dio capture and traffic analysis, without Flutter imports.

## More

- [Privacy and redaction](docs/privacy.md)
- [Recording format](docs/wire-format-v1.md)
- [Architecture](docs/architecture.md)
- [Contributing](CONTRIBUTING.md)
- [Progress and what's next](docs/PROGRESS.md)
- [Report an issue](https://github.com/ccosnean/flutter_dev_rig/issues)

This is a preview release, so the API may change.

## License

[MIT](LICENSE). Copyright (c) 2026 Cristian Cosneanu,
[Another IT Company](https://anotherit.company).

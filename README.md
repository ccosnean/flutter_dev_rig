# flutter_dev_rig

Developer tools that live inside your Flutter app and stay out of your production
builds.

Open it from anywhere with a gesture and pick a tool. The first built-in tool is a
network inspector: see every request your app makes, explore the JSON, find failed and
slow calls, decode JWTs, and copy a request as cURL. You can add your own tools next to
it.

![Dev Rig network inspector showing sample requests](https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/docs/images/inspector-desktop-dark.png)

## Install

```sh
flutter pub add flutter_dev_rig dio
```

## Use

Wrap your app and attach your Dio client:

```dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';

void main() {
  final dio = Dio();
  DevRig.attachDio(dio);

  runApp(
    DevRig(
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () =>
                  dio.get<Object?>('https://pub.dev/api/packages/dio'),
              child: const Text('Send a request'),
            ),
          ),
        ),
      ),
    ),
  );
}
```

Dev Rig is off unless you turn it on, in debug builds too:

```sh
flutter run --dart-define=DEV_RIG=true
```

Then **hold two fingers on the screen**, or **tap five times fast in one spot**.

It works with any router, because Dev Rig has its own navigator above your app.

## Production builds

Without `DEV_RIG=true`, `DevRig` returns your app unchanged, `attachDio` does nothing,
and the compiler drops the rest: the inspector, the triggers and your own tools. You
don't need an `if` around anything.

Two things keep that true:

- Create tools and triggers inside the `tools:` and `triggers:` functions, as below.
- Use `DevRig.session` and the inspector widgets only inside tools.

In Android and iOS release builds of a small test app, adding Dev Rig without the flag
didn't change the size of the compiled Dart code. Your own tools are dropped too, but
Flutter widgets that only they use, such as snack bars, can stay in native builds. If
that matters, put the tool's body inside `if (devRigEnabled) { … }`.

To include Dev Rig in a release build, such as staging, pass the same flag to
`flutter build`.

## Tools

<img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/docs/images/tools-page.png" alt="Dev Rig tools page with built-in and custom buttons" width="260">

Dev Rig opens on a page with one button per tool. Built-in and custom tools look the
same:

```dart
DevRig(
  tools: () => [
    NetworkTool(),
    DevRigTool(
      title: 'Clear cache',
      icon: Icons.delete_outline,
      onTap: (context) async {
        await cache.clear();
        DevRig.close();
      },
    ),
    DevRigTool.page(
      title: 'Feature flags',
      icon: Icons.flag_outlined,
      builder: (context) => const FeatureFlagsPage(),
    ),
  ],
  child: const MyApp(),
)
```

- `DevRigTool` runs a callback. `DevRigTool.page` opens a page inside Dev Rig.
- The `context` belongs to Dev Rig, not your app. Use it for snack bars, dialogs and
  pages inside Dev Rig.
- Without `tools:` you get the network inspector. With it, list `NetworkTool()` yourself
  if you want to keep it.

## Global triggers

A global trigger opens Dev Rig from anywhere in your app. Two are on by default:

| Trigger | Gesture | Good to know |
| --- | --- | --- |
| `TwoFingerLongPress` | Hold two fingers still for 0.45 seconds | Needs a touch screen. The touches are cancelled, so widgets underneath don't normally react |
| `RapidTaps` | Five taps in one spot within 1.5 seconds | Works with a mouse. The taps also reach your app |

Choose and adjust them with `triggers:`, which replaces the defaults:

```dart
DevRig(
  triggers: () => [
    TwoFingerLongPress(duration: const Duration(milliseconds: 800)),
    // Only in the top left corner.
    RapidTaps(count: 7, area: const Rect.fromLTWH(0, 0, 100, 100)),
  ],
  child: const MyApp(),
)
```

### Write your own

Extend `GlobalTrigger`: start listening in `start`, call `open` when Dev Rig should
appear, and clean up in `stop`. This one opens it with Ctrl+Shift+D:

```dart
class KeyboardTrigger extends GlobalTrigger {
  void Function()? _open;

  @override
  void start(void Function() open) {
    _open = open;
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void stop() => HardwareKeyboard.instance.removeHandler(_onKey);

  bool _onKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyD ||
        !keyboard.isControlPressed ||
        !keyboard.isShiftPressed) {
      return false;
    }
    _open?.call();
    return true;
  }
}
```

Add it with `triggers: () => [...DevRig.defaultTriggers(), KeyboardTrigger()]`.

- For another touch gesture, extend `PointerTrigger` and call `open()` from
  `onPointerEvent`.
- Shake isn't included. It needs a native sensor plugin, and native code can't be
  dropped from production builds. If your app already has one, call `open` from your own
  trigger.
- `DevRig.open()` opens it from a button or menu of your own.

## Show full content

Credentials such as `Authorization` headers and tokens are redacted before they're
stored. To see the real values, replace the session before attaching Dio:

```dart
DevRig.useSession(
  () => NetworkSession(
    captureEnabled: true,
    redactionPolicy: const RedactionPolicy.none(),
  ),
);
DevRig.attachDio(dio);
```

## What Dio capture sees

Call `attachDio` after adding interceptors that change requests, so Dev Rig sees the
result. The interceptor uses private weak request identity; it does not write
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
NetworkTool(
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

## Try the example and showcase

The [example](example/lib/main.dart) is a small app with Dev Rig and custom tools. Run
it with `cd example && flutter run -d chrome --dart-define=DEV_RIG=true`.

The showcase opens the inspector directly, with sample traffic.

Use Flutter **3.47.9** / Dart **3.13.7** (the tested stable toolchain):

```sh
cd example
flutter run -d chrome -t lib/showcase.dart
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

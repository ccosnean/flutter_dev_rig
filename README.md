# flutter_dev_rig

Developer tools that live inside your Flutter app and stay out of your production
builds. Hold two fingers on the screen, anywhere in the app, and pick a tool.

<img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/overview.webp" alt="Three phones: the list of network requests, a decoded JWT, and the build info page">

- **[Network](#network):** every request your app makes, with JSON you can explore, and
  tokens, cookies and other headers decoded. Copy anything, or a whole request as cURL.
  [Mock a response](#mock-a-response) to see how your app handles it.
- **[Build info](#build-info):** exactly which build is installed and what it runs on,
  ready to paste into a bug report.
- **[Your own tools](#your-own-tools):** a title and a callback, or a page.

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

Then **hold two fingers on the screen**, or **tap five times fast in one spot**. Dev Rig
opens as a sheet over your app. Drag it down by the handle or the title to close it.

It works with any router, because Dev Rig has its own navigator above your app.

## Network

Requests appear as they happen. The page works the same on phones and in wide windows,
where the list and the details sit side by side.

<img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/network.png" alt="A timeline of requests with method, path, status, duration and time" width="260"> <img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/filters.png" alt="Filters for status, method, host and duration" width="260"> <img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/dates.png" alt="A response body with a selected Unix timestamp, shown as a date in local time" width="260">

![The list of requests next to a response body in a wide window](https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/docs/images/inspector-desktop-dark.png)

- **Find a request:** search URLs, methods and status codes, and bodies too if you want.
  Filter by status, method, host and duration.
- **Change the view:** a timeline, endpoints with call count, average time and failures,
  or a tree of hosts and paths.
- **Read it:** swipe between overview, request, response and timing. JSON opens fully
  expanded, with folding, wrapping and a search that also looks inside folded parts.
- **Copy it:** tap a row to select it, and all of it for an object. Hold a row to select
  several, by dragging or with more taps. Copy the value, the line, its key, JSONPath or JSON Pointer.
- **Share it:** copy a request as cURL or JSON, or the whole session. Nothing is
  uploaded, and only [mocks](#mock-a-response) are written to disk.

With a keyboard: Ctrl/Cmd+F searches, arrow keys move and fold, Shift+arrows and
Shift+click extend the selection, Ctrl/Cmd+C copies and Esc clears. In the list,
Alt+Up/Down goes to the next request.

### Mock a response

Open a request and tap **Mock**. Change the status, headers or body, and choose whether the
next request like it gets this response, or every one. Nothing is sent to the server, and the
list shows the answer as `Mock 500`.

<img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/mock.png" alt="The mock editor with the requests to answer, status, headers and body" width="260">

- In the body, tap a value or an object and **Edit** it in place. Text is edited without
  quotes, and a value can become a number, `true`, `false` or `null`. Hold a line to edit or
  remove several. Parts over 10,000 characters can only be replaced as a whole, because typing
  in them is slow.
- Headers work the same way: edit one as a name and value or as raw text, hold a row to edit or
  remove several, or add one.
- **Edit as text** opens all headers or the whole body on a page of its own.
- A mock answers requests with the same method, host and path. It can also ask for the same
  query or request body, which tells GraphQL calls apart. Headers are never compared. If one of
  your [endpoint rules](#group-endpoints) matches, the mock can cover the whole group.
- If several mocks match, the one that asks for the most answers.
- The button with the arrows next to **Pause capture** lists your mocks, to switch, change or
  delete them. A mock for the next request switches off after it, and can be used again.
- Your app can't tell the difference: `validateStatus`, response types and your interceptors
  work as usual, so a mocked 401 can start your token refresh.
- Mocks are saved on the device and still work after a restart, from the first request on.
  The log says when some are on. They include response data, so if that shouldn't be on
  disk, pass `keepMocks: false` to `DevRig.useSession`.

If an interceptor of yours rewrites response bodies, the captured body is what it made of
them. A mock goes through it again, so change the body back to what the server sends.

You can also add them in code, in tests for example:

```dart
session.mocks.save(
  ResponseMock(
    method: 'GET',
    origin: 'https://api.example.com',
    path: '/v1/cart',
    statusCode: 503,
  ),
);
```

### What it decodes

Select an underlined value. Short readings, such as a local date, show in the bar.
**Decode** opens the rest as JSON, where values can be decoded again: a cookie that holds
JSON, or a link inside a token.

| Value | Where | You see |
| --- | --- | --- |
| JWT | Anywhere, after `Bearer` or another scheme too | Header, claims, and whether it expired |
| `Basic` credentials | Anywhere | User name and password |
| AWS, Digest and OAuth 1 signatures | `Authorization` | Each part, such as key, region and signed headers |
| Challenges | `WWW-Authenticate` | Scheme, realm, error |
| Cookies | `Cookie`, `Set-Cookie` | Names, unescaped values, attributes |
| Traces | `traceparent`, `X-Amzn-Trace-Id`, `baggage` | IDs, sampling, start time |
| Other headers | `Link`, `Content-Disposition`, `Server-Timing`, `Content-Security-Policy` | Their parts |
| Digests | `Content-MD5`, `Digest`, `X-Goog-Hash` | Hex, as command-line tools print them |
| Dates | ISO, HTTP and AWS dates; Unix times in fields named like a date | UTC and local time |
| Lifetimes and sizes | `Cache-Control`, `Retry-After`, `expires_in`, `Content-Length` | `max-age is 5 min`, `47.1 KiB` |
| Base64, data URLs | Anywhere | Text or JSON; type, size and first bytes of binary data |
| URLs, query strings, escaped text, JSON in a string | Anywhere | Their unescaped parts |

All of it happens on the device. Signatures aren't verified, and encrypted tokens (JWE)
only show their header. With the default privacy policy, credentials are redacted when
they are captured, so there is nothing left to decode.

<img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/headers.png" alt="Request headers with underlined values and a Decode JWT action" width="260"> <img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/jwt.png" alt="The decoded header and claims of a JWT, with its expiry" width="260"> <img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/cookies.png" alt="A cookie header decoded into names and values" width="260">

### Show full content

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

### Group endpoints

IDs in paths are only grouped by rules you write, so years and version numbers are never
mistaken for IDs:

```dart
NetworkTool(
  endpointRules: [
    EndpointRule(pattern: RegExp(r'^/users/[^/]+$'), template: '/users/:id'),
  ],
)
```

### What Dio capture sees

Call `attachDio` after adding interceptors that change requests, so Dev Rig sees the
result. The interceptor uses private weak request identity; it does not write
into `RequestOptions.extra`, consume streams, retry, or alter Dio's error handling. It
replaces responses only for the mocks you add; interceptors after it don't see those
requests. Later interceptors that clone request options or short-circuit
remaining callbacks can limit what it observes. Redirect hops are not separate
attempts. Browser visibility is subject to CORS and browser header restrictions.

Dio reports the total duration only, so there are no DNS or TLS timings.

## Build info

<img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/build-info.png" alt="Build info with the app version, installer, dates, build mode and Flutter versions" width="260"> <img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/screenshots/build-info-device.png" alt="Build info with device, screen, accessibility and bundle details" width="260">

- **App:** version, build number, identifier, installer, install and update times, and
  signing certificate.
- **Build:** mode, compiler, renderer, and Flutter, engine and Dart versions.
- **Device and screen:** system, memory, languages, time zone, size, refresh rate, text
  size and accessibility settings.
- **Bundle:** included libraries and assets.

Rows that a platform doesn't report are left out. Tap rows to copy them, or use
**Copy all**.

Add rows of your own with `details`, which may be async:

```dart
BuildInfoTool(
  details: () => {
    'Git commit': const String.fromEnvironment('GIT_COMMIT'),
    'API': 'Staging',
  },
)
```

Set the commit with `--dart-define=GIT_COMMIT=$(git rev-parse --short HEAD)`.

## Your own tools

<img src="https://raw.githubusercontent.com/ccosnean/flutter_dev_rig/main/docs/images/tools-page.png" alt="Dev Rig as a sheet over an app, with a list of built-in and custom tools" width="260">

Built-in and custom tools look the same:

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
- `tools:` replaces the built-in tools, so list `NetworkTool()` and `BuildInfoTool()`
  if you want to keep them.
- `NetworkRequestDetails`, `JsonExplorer(text: json)` and `NetworkSessionSummary` are
  widgets you can use in your own pages. `DevRigTheme.light()` and `.dark()` match them.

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
- Shake isn't included, because it would add a sensor plugin to every app. If yours
  already has one, call `open` from your own trigger.
- `DevRig.open()` opens it from a button or menu of your own.

## Production builds

Without `DEV_RIG=true`, `DevRig` returns your app unchanged, `attachDio` does nothing,
and the compiler drops the rest: the built-in tools, the triggers and your own tools. You
don't need an `if` around anything.

Two things keep that true:

- Create tools and triggers inside the `tools:` and `triggers:` functions, as above.
- Use `DevRig.session` and the inspector widgets only inside tools.

In Android and iOS release builds of a small test app, adding Dev Rig without the flag
didn't change the size of the compiled Dart code. What stays is the native part of
`package_info_plus`, which build info uses: it added under 1 KB to the APK and about
16 KB to the iOS app.

Your own tools are dropped too, but Flutter widgets that only they use, such as snack
bars, can stay in native builds. If that matters, put the tool's body inside
`if (devRigEnabled) { … }`.

To include Dev Rig in a release build, such as staging, pass the same flag to
`flutter build`.

## Privacy and limits

With `RedactionPolicy.none()`, which the example uses, headers, query values,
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

## Try the example

The [example](example/lib/main.dart) is a small app wrapped with Dev Rig:

```sh
cd example
flutter run -d chrome --dart-define=DEV_RIG=true
```

For a phone, run `flutter create --platforms=android,ios .` in `example` first; only the
web runner is in the repository.

Tap **Play demo** in the app, then open Dev Rig. A made-up shopping session arrives call
by call: sign-in, search, a checkout with an expired token, a refresh, and a bad
connection. Nothing is sent. Good ones to open:

| Call | Shows |
| --- | --- |
| `GET /v1/products/sku_1042` | One of each in the body: dates, Unix times, Base64, a JWT, JSON in a string |
| `POST /oauth/token` | `Basic` credentials, form fields, tokens, two cookies |
| `GET /v1/config` | Lifetimes, an HTTP date, a security policy |
| `GET /v1/products` | Page links, server timing, a rate limit |
| `GET /products/sku_1042.webp` | A signed AWS URL and a digest |
| `POST /v1/checkout` | The 401 with an expired token and its challenge, a 422, an encrypted JWE |
| `POST /v1/batch` | A JWT in a custom header |
| `PUT /v1/me/avatar` | An upload, without keeping the file |

`flutter run -d chrome -t lib/showcase.dart` opens the inspector directly, with the same
session loaded, a theme switch, and a menu that adds 1,200 records or sends real requests
to a local server. Start that with `dart run tools/demo_server.dart` in the repository
root. It answers with JSON, errors, redirects, large and binary bodies, and a slow call.
For a server elsewhere, add `--dart-define=DEV_RIG_DEMO_URL=http://your-test-host:6061`.

Tested with Flutter **3.47.9** and Dart **3.13.7**.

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

Until 1.0, the API may change in minor versions such as 0.2.0. The
[changelog](CHANGELOG.md) says how to upgrade.

## License

[MIT](LICENSE). Copyright (c) 2026 Cristian Cosneanu,
[Another IT Company](https://anotherit.company).

# Architecture

Dev Rig is one package with separate layers under `lib/src`:

```mermaid
flowchart BT
  network[network: inspector, JSON explorer] --> analysis[network/analysis]
  network --> core[core: models, redaction, session, export]
  analysis --> core
  dio[dio: capture] --> core
  rig[DevRig, NetworkTool, BuildInfoTool] --> app[app: build flag, theme, host, tools page, triggers]
  rig --> network
  rig --> info[build_info: app, build and device facts]
  info --> widgets[network/widgets: shared rows, title and floating bar]
  rig --> dio
```

`flutter_dev_rig.dart` exports everything. `headless.dart` exports `core`, `dio` and
`network/analysis`, which are free of Flutter, for command-line scripts.

`DevRig` is the only place that checks the build flag. When it's off, `build` returns the
app and nothing else refers to the host, so the compiler drops it. Tools and triggers are
passed as functions so that the app's own ones are dropped too.
`tools/check_tree_shaking.sh` builds the example both ways and checks this.

Native builds are stricter than web: the compiler analyses any function passed as a
value, even if it's never called, and keeps the Flutter widgets it mentions. That's why
the default tools are applied in `build` and the built-in tools check the flag again. The
script covers web only, so after changing either, compare the size of a native release
build with and without Dev Rig.

`DevRigHost` stacks Dev Rig above the app, as a sheet with its own navigator and theme. It isn't a
MaterialApp, which would change the app's title and browser URL. While open it takes the
back button first, and on Android it stops the covered pages from accepting the back
gesture. Triggers listen on Flutter's global pointer route, so they see events without
competing with the app's gestures.

It's one package because Dart code an app doesn't reach is dropped from release builds,
so splitting it wouldn't make apps smaller. The cost is that every app resolves Dio, even
if it doesn't use it.

Native plugin code and assets aren't tree-shaken, so tools should be plain Dart. Build
info is the exception: the app's version and installer are only available natively. In a
small test app without the flag, `package_info_plus` 10.2 added 752 bytes to the arm64
APK and about 16 KB to the iOS app, and the compiled Dart code kept its size. The version
range starts at 8.3.0 so that apps on an older major version aren't forced to upgrade.

`tools/check_boundaries.dart` guards the imports between layers. It allows dart:io only in
files named `_io.dart`, which are imported conditionally.

```mermaid
flowchart LR
  request[Dio request hook] --> adapter[Bounded capture adapter]
  adapter --> sanitizer[CaptureSanitizer]
  sanitizer --> store[NetworkSession]
  response[Dio response / error hook] --> adapter
  store --> view[NetworkSessionView snapshots + invalidations]
  view --> queries[Search / grouping / filters]
  view --> ui[Inspector and JSON explorer]
  view --> export[Policy-aware JSON / cURL]
```

The adapter uses an instance-scoped `Expando<String>` keyed by RequestOptions.
It does not mutate requests, user extra maps, responses or exceptions. Correct
handlers are continued once outside observer try/catch blocks. Capture failures
increment a numeric observerErrorCount without logging their contents. Request
identity is weakly held; multiple clients may share a session.

Append the adapter after request-mutating interceptors. Metadata reflects the
hooks it sees. Cloning RequestOptions later, reusing the same RequestOptions object
for concurrent fetches, or bypassing downstream hooks can defeat identity-based
correlation. Normal Dio request methods create distinct options. Redirects are
observed as the final result, not a fabricated per-hop attempt sequence.

Each operation has a stable ID and start sequence, separate from its attempt ID.
This release records one transport attempt per operation. Received status codes
and terminal state remain separate: a response accepted by Dio can have status
500; an HTTP response rejected by Dio still keeps its captured response body.
Connection errors and cancellation can have no response.

Store updates preserve insertion order and emit coalesced asynchronous
invalidations. Views pull immutable lists rather than receiving full snapshots in
every queued event. Pausing prevents new records; accepted in-flight operations can
finish. Clearing or FIFO eviction prevents late resurrection, and close clears
retained references. Stopwatches measure elapsed time independently of UTC wall
clock rollback. No DNS/TLS phase or application source frame is invented.

Header maps and their value lists are copied/frozen. Bodies retain one bounded JSON
or text string rather than both raw and pretty-printed trees. Accounting is
2 × serialized UTF-8 size + 1,024 bytes per record. Count and byte limits both evict
oldest-first; individually oversized records are rejected/removed. This estimates
retained cost, not VM heap or external snapshot ownership.

Inspector selection uses stable IDs. A phone opens a normal Navigator route;
a wide view uses a resizable list/details split. Data projection is shared across
chronology, endpoint groups and path hierarchy. Endpoint normalization requires
explicit full-path matching rules; numeric segments are not guessed.

JSON parsing/indexing is bounded to 1 MiB, 50,000 nodes and depth 64. It indexes
parents, paths and children once, then lazily builds visible Flutter rows. Search
is capped at 500 matches and reveals ancestors. The widget opens every indexed
container by default and flattens pretty JSON lines with opening/closing punctuation;
the global index limits still apply and Flutter creates rows lazily. Selection does
not collapse a node; chevrons do. Visible rows run bounded recognizers.

`recognizeValue` and `recognizeHeader` are the only way into decoding, for headers, query
parameters, bodies and build details. Header syntaxes live in `header_decoders.dart`: each
returns JSON, or null when a value doesn't follow the syntax, so a new one needs no UI.
Decoding happens locally. Full-content capture is selected
with RedactionPolicy.none(); the inspector passes that policy through details,
decoding and export without changing the portable record schema.

Mocks live in `NetworkSession.mocks`, in core, so they work without the inspector and
while capture is paused. The Dio adapter looks for one before recording a request, using the
sanitized URL because that's what mocks are made from. It then runs the request through a
second Dio whose HTTP adapter returns the mock, and passes the outcome on with
`resolve` or `reject`. That way Dio itself decodes the body, applies the response type and
validates the status, and all response and error interceptors run. The app's own HTTP adapter isn't
wrapped, because apps cast it to configure certificates or proxies.

Only `DevRig` saves mocks: core has the `MockStorage` interface, and `app/mock_storage_*`
implements it with a file or `localStorage`. Reading is synchronous, so that saved mocks answer
the first request of the app, which rules out `path_provider` and its method channels. The
folder follows from the temporary directory on iOS and Android. Widget tests save nothing.

The local demo API under tools/ uses dart:io outside the shared libraries. It
supports actual HTTP tests and is separate from mocks.
Synthetic showcase fixtures use the same session store with explicit provenance.

The implemented adapter follows the pinned
[Dio interceptor API](https://pub.dev/documentation/dio/latest/dio/Interceptor-class.html).
The v1 recording schema remains framework neutral; no future DevTools transport,
source-stack collector or contract interfaces are scaffolded.

# Architecture

```mermaid
flowchart BT
  showcase[example/showcase] --> network[network_dev_rig]
  showcase --> main[flutter_dev_rig]
  showcase --> dio[dio_dev_rig]
  network --> main
  network --> base[dev_rig_core]
  main --> base
  dio --> base
  dio --> transport[Dio]
  main --> framework[Flutter]
```

`dev_rig_core` is the shared base. It has no runtime dependencies beyond Dart and imports
neither Flutter nor Dio. `flutter_dev_rig` is the package every app adds; it holds the
build flag and theme, and knows nothing about individual tools. Tools such as
`network_dev_rig` build on it. Adapters such as `dio_dev_rig` depend only on the base,
so an app pulls in Dio support only if it uses Dio. The app chooses its adapters and
owns their lifetime.

Inside `network_dev_rig`, JSON indexing, JWT decoding, recognizers and traffic queries
are free of Flutter and exposed through `analysis.dart` for command-line use.

`tools/check_boundaries.dart` guards these dependencies, cross-package src imports,
Flutter imports in the analysis code, and unconditional dart:io imports in public
library implementations.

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
not collapse a node; chevrons do. Visible rows run bounded recognizers. JWT and
Base64 decoding happen explicitly and locally. Full-content capture is selected
with RedactionPolicy.none(); the inspector passes that policy through details,
decoding and export without changing the portable record schema.

The local demo API under tools/ uses dart:io outside the shared libraries. It
supports actual HTTP tests but is not a stubbing engine inside any package.
Synthetic showcase fixtures use the same session store with explicit provenance.

Tooling uses [Dart pub workspaces](https://dart.dev/tools/pub/workspaces).
The implemented adapter follows the pinned
[Dio interceptor API](https://pub.dev/documentation/dio/latest/dio/Interceptor-class.html).
The v1 recording schema remains framework neutral; no future DevTools transport,
source-stack collector, stubbing engine or contract interfaces are scaffolded.

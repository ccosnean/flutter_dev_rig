# Dev Rig recording format v1

The v1 wire representation is a JSON object produced by `NetworkRecording.toJson()`
and decoded with `NetworkRecording.fromJson()`. It serializes captured
values. It is not HAR and has no fixture substitution semantics.

```json
{
  "schemaVersion": 1,
  "session": {
    "sessionId": "session-001",
    "startedAt": "2026-10-23T12:00:00.000Z"
  },
  "records": [
    {
      "operationId": "session-001/op-1",
      "sessionId": "session-001",
      "sequence": 1,
      "protocol": "http",
      "state": "succeeded",
      "request": {
        "method": "GET",
        "url": "https://example.test/catalog",
        "headers": {}
      },
      "delivered": {"statusCode": 200, "headers": {}},
      "startedAt": "2026-10-23T12:00:00.000Z",
      "endedAt": "2026-10-23T12:00:00.042Z",
      "elapsedUs": 42000,
      "attempts": [
        {
          "attemptId": "session-001/op-1/attempt-1",
          "operationId": "session-001/op-1",
          "startedAt": "2026-10-23T12:00:00.000Z",
          "elapsedUs": 42000,
          "origin": "network",
          "statusCode": 200
        }
      ],
      "captureSource": "showcase-fixture"
    }
  ]
}
```

## Envelope and operations

| Field | Meaning |
| --- | --- |
| `schemaVersion` | Required integer `1`; applies to the entire document |
| `session` | Required nonempty `sessionId` and ISO 8601 `startedAt` |
| `records` | Required oldest-first list; unique operation IDs and increasing positive sequences |
| `operationId`, `sessionId` | Stable identity; each record belongs to the envelope's session |
| `sequence` | Start order, independent of timestamps; gaps are allowed after eviction |
| `protocol` | `http` in this implementation |
| `state` | `pending`, `succeeded`, `failed`, `cancelled` |
| `request` | Required request snapshot |
| `delivered` | Optional response snapshot, including failed HTTP responses |
| `failure` | Optional failure snapshot; required for failed/cancelled states |
| `startedAt`, `endedAt` | Start required, end only on terminal records; emitted as UTC ISO 8601 |
| `elapsedUs` | Nonnegative integer microseconds; only on terminal records; monotonic duration |
| `attempts` | Nonempty array of uniquely identified attempts belonging to this operation |
| `captureSource` | Required provenance string, e.g. `manual` or `showcase-fixture` |

Pending operations omit outcome, end and elapsed fields. Success requires a
response and forbids a failure. Response failures require a response; cancellation
requires the `cancelled` failure category. Received status code is independent of
the operation state. Elapsed microseconds preserve sub-millisecond durations.

## Nested values

Requests contain `method` (normalized uppercase HTTP token), `url` (absolute
HTTP(S); user-info/fragments depend on capture policy), `headers` (lowercase names mapped to string
arrays), and optional `body`. URL components and query values are derived from
the URL rather than duplicated. Content type is retained in headers.

Responses contain `statusCode` (100–599), optional `statusMessage`, `headers` and
optional `body`. Header arrays preserve value order; duplicate key case variants
are combined. No received response means no `delivered` field.

A body has `kind`: `json`, `text`, `form`, `multipart`, `binary`, or `unknown`.
It has either `text` or `unavailableReason`, plus optional nonnegative
`originalSizeBytes` when the original size is known. `isRedacted` and `isTruncated`
are booleans defaulting to false when absent. JSON text is encoded once within the
document; it is not also retained as a tree. `isTruncated` can mean entirely omitted
due to the preview limit, explained by `unavailableReason`. Unknown original size
is omitted rather than guessed.

A failure has a `category` and optional policy-filtered `message`. Categories are
`response`, `connection`, `connectTimeout`, `sendTimeout`, `receiveTimeout`,
`certificate`, `cancelled`, `unknown`.

An attempt has `attemptId`, `operationId`, `startedAt` and `origin` (`network`, or
`mock` if a mock answered and nothing was sent; readers before 0.2.0 reject `mock`),
with optional `elapsedUs`, `statusCode` and `failureCategory`. The inspector creates exactly
one attempt per operation; the model preserves the logical-operation distinction.

## Compatibility and trust

Unknown additive object fields are ignored. Unknown schema versions, enum values,
invalid types and contradictory operation states are rejected. New enum semantics
or required fields require explicit compatibility review and may require v2.
Optional nulls and omitted optional fields decode equivalently. UTC emission
normalizes supplied offsets; local timestamp inputs use Dart's local-time parsing.
Always include a timezone when producing interoperable documents.

The envelope decoder raises `FormatException` with a generic message that does
not repeat invalid input values. Low-level value constructors validate their own
fields; use the envelope decoder for untrusted structure. This is a data codec,
not an untrusted-file size/depth gate or a sanitization boundary. Bound incoming
file size before JSON decoding if an import workflow is introduced later.

The executable round-trip and rejection cases are in
`test/core/wire_format_test.dart`.

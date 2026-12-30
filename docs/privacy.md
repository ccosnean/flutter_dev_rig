# Capture privacy

## Full-content inspection

At the user's request, the showcase uses `RedactionPolicy.none()`. This explicitly
retains credential headers, URL user-info/query/fragments, JSON/form fields, JWTs,
unstructured text, response status messages and Dio's string error messages.
The inspector passes this policy through body/URL recognition and JSON/cURL export,
so displayed values are not silently redacted again when copied. No extra approval
or confirmation is required to inspect or copy captured content.

`NetworkSession` still defaults to redacted capture for callers that do not
select a policy. To use the showcase behavior in another app:

```dart
final session = NetworkSession(
  captureEnabled: true,
  redactionPolicy: const RedactionPolicy.none(),
);
```

This mode preserves the existing resource bounds and non-interference rules.
Streams are not consumed; binary bodies and multipart file contents/names remain
omitted. It does not recover values from records captured with redaction enabled.
JWT decoding is local and bounded to 16 KiB encoded input, 5,000 JSON nodes and
32 levels. Three-part tokens expose header/claims, with NumericDate interpretations
for `iat`, `nbf`, and `exp`. Five-part JWE tokens expose their protected header only.
No signature verification, remote key fetch, or encrypted-claims decryption occurs.
See [JWT](https://www.rfc-editor.org/rfc/rfc7519.html) and
[JWE](https://www.rfc-editor.org/rfc/rfc7516.html) for these distinct representations.

The following describes the redacted policy, which remains available as an option.

The Dio adapter constructs sanitized previews and the session sanitizes again
before retaining any request, response or failure. UI, search, recognizers and
copy/export use those retained values. Export formatters apply sanitization again
as defense in depth. Structural model constructors and `NetworkRecording.fromJson`
are data codecs, not an untrusted-import privacy boundary; pass imported records
through a sanitizer before displaying them independently.

## Defaults

Recording is disabled until explicitly enabled. Captured requests are not saved to disk;
[mocks](#mocks) are. There is no background network traffic, hosted dashboard, credential upload or remote logging.
The showcase alone enables its fixture/test session explicitly.

Sensitive key matching removes punctuation and case distinctions. It covers
Authorization, Proxy-Authorization, Cookie, Set-Cookie, X-Api-Key and common token,
password, secret, key, code, session, CSRF, signature and credential fields.
Signed URL keys include X-Amz-Signature, X-Amz-Credential, X-Amz-Security-Token,
X-Goog-Signature, X-Goog-Credential and sig. Policies add names or regular
expressions within redacted mode. Select `RedactionPolicy.none()` to disable redaction.

JSON and form fields are redacted recursively, including arrays. JWT-like strings
are recognized before redaction and retain only `<REDACTED:JWT>`, without claims.
Repeated sanitization preserves that marker. URL user-info and fragments are
removed; sensitive query values, credential path segments and nested HTTP URLs
are sanitized. Nested URL traversal stops after four levels. String pattern
scrubbing also handles recognizable JWT, Bearer/Basic and credential assignments.

Headers are capped at 128 entries, 32 values per entry and a 32 Ki-character total
budget, with individual string limits. Unknown header objects are not stringified.
In redacted mode, status messages and raw exception text/objects/stacks are not retained. Failures
use fixed descriptions for categories such as timeout, cancellation and response.
No user `extra` metadata is collected.

## Bodies and decoding

- Default preview budget: 256 KiB; hard maximum: 1 MiB.
- Recursive sanitization: 20,000 nodes and 64 levels maximum. Cycles get a safe
  marker; arbitrary objects never have toJson/toString invoked by the observer.
- Large text is rejected before decoding. A sanitized preview that exceeds limits
  is omitted with an explicit reason and truncation flag.
- Unstructured/malformed text is omitted by default. The explicit
  `allowUnstructuredText: true` option applies bounded pattern scrubbing but cannot
  recognize arbitrary free-form secrets.
- Multipart fields are sanitized; file content, names and paths are omitted.
  Upload streams are not finalized or read by the inspector.
- Binary and streaming content is not decoded or consumed. Dio's own decoding or
  buffering behavior is unchanged; the inspector adds no body buffering to streams.
- Base64 inspection is explicit and bounded to 4,096 encoded characters. Decoded
  JSON is sanitized; unstructured decoded text is omitted, and binary data shows only its
  type and size. In full-content mode, text/JSON is shown without credential redaction,
  and binary data with its first 64 bytes.
- Headers and query parameters are decoded from what was retained. Credentials and
  cookies are redacted on capture, so they can only be decoded in full-content mode.
  JWT header/claims decoding is available for captured tokens; redacted markers
  cannot be decoded. JWE decryption and signature verification are not implemented.

## Mocks

A mock is made from a captured request, so it has what the policy kept. Redacted headers are
left out of it, and redacted body values stay as markers until you replace them. What you type
into a mock isn't redacted. A request that a mock answers isn't sent.

`DevRig` saves mocks on the device, unencrypted, so that they work after a restart. That
includes the headers and body of the response, and the query and body of the request if the
mock asks for them. In full-content mode they have credentials in them.

- On iOS and Android it's the file `dev_rig_mocks.json` in the app's private storage, in
  `Library/Caches` or `no_backup`, which aren't backed up.
- On desktops the file is in the user's cache folder.
- Browsers use `localStorage`, which other scripts of the same origin can read.

Deleting the last mock deletes the file. `DevRig.useSession(…, keepMocks: false)` deletes it
too and saves nothing. A build without `DEV_RIG=true` never reads it, but doesn't delete it
either. A session that you create yourself saves mocks only if you call `mocks.keepIn`.

## What this policy does not guarantee

Known-key/pattern redaction is not general data-loss prevention. Personal or business
information in ordinary fields, credentials under unrecognized names, and encoded
content may remain. Add domain-specific sensitive keys and review exports. Do not
put credentials into explicit session IDs, provenance labels or other identifiers.
Low-level explorer/recognizer APIs display the input supplied by their caller.

Copied cURL uses POSIX single-quote escaping, omits transport-calculated headers,
and annotates unreplayable/truncated bodies. Redacted exports omit credentials;
full-content exports preserve them. Neither reconstructs multipart/streaming transfers.

Retention defaults to 500 records and 16 MiB accounted size. Accounting is an
estimate, not an exact heap cap; caller-held immutable snapshots and temporary
encoding/decoding allocations remain outside it. Clear/close remove the store's
references; previously returned snapshots cannot be revoked.

`DevRig.attachDio` captures only in builds made with `--dart-define=DEV_RIG=true`, so set
it only for authorized test builds. If you use `DevRigDioInterceptor` directly, guard it
with `devRigEnabled`.
Interceptor order, CORS visibility, redirect handling and short-circuiting
interceptors constrain what can be observed; see the README and architecture notes.

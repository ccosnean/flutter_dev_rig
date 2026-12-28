# app_network_dio

Non-invasive Dio capture, depending only on Dio and app_network_core.

```dart
import 'package:app_network_dio/app_network_dio.dart';

final capture = AppNetworkDioInterceptor(session: session);
dio.interceptors.add(capture);
// Remove it when appropriate; the caller owns Dio and the session.
// dio.interceptors.remove(capture);
```

Enable the core session explicitly in an authorized debug/test build. Requests,
responses, errors and extra maps are not changed. The observer does not retry or
consume streams. Headers, queries and inspectable bodies follow the session policy.
`RedactionPolicy.none()` preserves credentials and string error messages; the
default policy redacts them. File names/content, binary and stream content remain
omitted without consuming uploads or responses.

Append after request-mutating interceptors. Later cloning of RequestOptions,
concurrent reuse of the same options object or short-circuiting hooks can limit
capture. Redirect hops are not separate attempts. Browser captures are subject to
CORS/header visibility. observerErrorCount counts internal failures without secrets.

See the repository README for the tested external-app path dependency override,
privacy limits and local HTTP smoke test. This package remains unpublished.

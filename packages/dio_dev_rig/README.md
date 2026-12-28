# dio_dev_rig

Non-invasive Dio capture, depending only on Dio and dev_rig_core.

```dart
import 'package:dio_dev_rig/dio_dev_rig.dart';

final capture = DevRigDioInterceptor(session: session);
dio.interceptors.add(capture);
// Remove it when appropriate; the caller owns Dio and the session.
// dio.interceptors.remove(capture);
```

Enable the session explicitly in an authorized debug/test build. Requests,
responses, errors and extra maps are not changed. The observer does not retry or
consume streams. Headers, queries and inspectable bodies follow the session policy.
`RedactionPolicy.none()` preserves credentials and string error messages; the
default policy redacts them. File names/content, binary and stream content remain
omitted without consuming uploads or responses.

Append after request-mutating interceptors. Later cloning of RequestOptions,
concurrent reuse of the same options object or short-circuiting hooks can limit
capture. Redirect hops are not separate attempts. Browser captures are subject to
CORS/header visibility. observerErrorCount counts internal failures without secrets.

See the [repository README](https://github.com/ccosnean/flutter_dev_rig#readme) for setup, privacy limits and the local
HTTP smoke test. This is a preview release; the API may change. MIT licensed. See [LICENSE](LICENSE).

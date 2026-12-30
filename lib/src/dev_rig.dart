import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

import 'app/dev_rig_build.dart';
import 'app/dev_rig_host.dart';
import 'app/dev_rig_tool.dart';
import 'app/global_trigger.dart';
import 'app/mock_storage_io.dart'
    if (dart.library.js_interop) 'app/mock_storage_web.dart';
import 'build_info_tool.dart';
import 'core/core.dart';
import 'dio/dev_rig_dio_interceptor.dart';
import 'network_tool.dart';

/// Adds Dev Rig to an app. Wrap the whole app with it:
///
/// ```dart
/// runApp(DevRig(child: MyApp()));
/// ```
///
/// Everything here does nothing unless the app is built with
/// `--dart-define=DEV_RIG=true`, and the compiler then drops the rest of
/// Dev Rig. No `if` is needed around it.
class DevRig extends StatelessWidget {
  const DevRig({required this.child, this.tools, this.triggers, super.key});

  // The defaults are applied in build, behind the flag. As default parameter
  // values, native builds would keep the Flutter widgets that they use.

  /// Returns the list of tools, [defaultTools] if null. It's a
  /// function so the compiler can drop your own tools from production too.
  final List<DevRigTool> Function()? tools;

  /// Returns the gestures or other events that open Dev Rig, [defaultTriggers]
  /// if null.
  final List<GlobalTrigger> Function()? triggers;

  final Widget child;

  /// The network inspector and build info.
  static List<DevRigTool> defaultTools() => [NetworkTool(), BuildInfoTool()];

  /// A two-finger long press, and five fast taps in the same spot.
  static List<GlobalTrigger> defaultTriggers() => [
    TwoFingerLongPress(),
    RapidTaps(),
  ];

  /// Records the requests made by [dio] in [session]. Call it after adding any
  /// interceptors that change requests.
  static void attachDio(Dio dio) {
    if (devRigEnabled) _attachDio(dio);
  }

  // Native builds drop a method that is never called, but can keep traces of
  // code that follows an early return. So each check wraps a single call.
  static void _attachDio(Dio dio) {
    if (dio.interceptors.any((i) => i is DevRigDioInterceptor)) return;
    dio.interceptors.add(DevRigDioInterceptor(session: session));
  }

  /// Replaces the default session, for example to change what is redacted.
  /// Call it before [attachDio].
  ///
  /// Mocks are saved on the device, with the response data in them. Set
  /// [keepMocks] to false to delete saved ones and only keep them in memory.
  static void useSession(
    NetworkSession Function() create, {
    bool keepMocks = true,
  }) {
    if (devRigEnabled) _useSession(create, keepMocks);
  }

  static void _useSession(NetworkSession Function() create, bool keepMocks) {
    if (_session != null) {
      throw StateError('Call DevRig.useSession before DevRig.attachDio.');
    }
    _session = _withMocks(create(), keep: keepMocks);
  }

  static NetworkSession _withMocks(
    NetworkSession session, {
    required bool keep,
  }) {
    final storage = deviceMockStorage();
    if (storage == null) return session;
    if (keep) {
      session.mocks.keepIn(storage);
      final count = session.mocks.enabledCount;
      // Otherwise it's easy to forget why the server isn't asked.
      if (count > 0) {
        debugPrint(
          'Dev Rig: $count ${count == 1 ? 'mock is' : 'mocks are'} on.',
        );
      }
    } else {
      try {
        storage.write(null);
      } on Object {
        // There is nothing saved, or no access to it.
      }
    }
    return session;
  }

  /// The captured requests. Use it only inside tools: referring to it elsewhere
  /// keeps its code in production builds.
  static NetworkSession get session =>
      _session ??= _withMocks(NetworkSession(captureEnabled: true), keep: true);
  static NetworkSession? _session;

  /// Opens Dev Rig from your own code.
  static void open() {
    if (devRigEnabled) DevRigHost.current?.open();
  }

  /// Returns to the app.
  static void close() {
    if (devRigEnabled) DevRigHost.current?.close();
  }

  @override
  Widget build(BuildContext context) => devRigEnabled
      ? DevRigHost(
          tools: tools ?? defaultTools,
          triggers: triggers ?? defaultTriggers,
          child: child,
        )
      : child;
}

import 'package:flutter/foundation.dart';

/// Whether Dev Rig belongs in this build.
///
/// On in debug and profile builds, off in release builds. Override it with
/// `--dart-define=DEV_RIG=true` or `--dart-define=DEV_RIG=false`.
///
/// This must stay a compile-time constant. Guard Dev Rig code with
/// `if (devRigEnabled) { … }` or `devRigEnabled ? … : …`, so the compiler can
/// drop it from builds where it's false.
const bool devRigEnabled = bool.fromEnvironment(
  'DEV_RIG',
  defaultValue: !kReleaseMode,
);

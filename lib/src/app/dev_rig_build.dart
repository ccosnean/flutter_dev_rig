/// Whether Dev Rig is part of this build. Off unless the app is built or run
/// with `--dart-define=DEV_RIG=true`, in debug as well as release.
///
/// `DevRig` checks this for you. Use it only to guard code of your own that
/// should exist when Dev Rig does. It must stay a compile-time constant, so the
/// compiler can drop everything behind it.
const bool devRigEnabled = bool.fromEnvironment('DEV_RIG');

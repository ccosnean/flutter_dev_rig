/// In-app developer tools for Flutter that stay out of production builds.
///
/// Wrap your app with `DevRig` and run it with `--dart-define=DEV_RIG=true`.
library;

export 'headless.dart';
export 'src/app/dev_rig_build.dart';
export 'src/app/dev_rig_theme.dart';
export 'src/app/dev_rig_tool.dart';
export 'src/app/global_trigger.dart';
export 'src/build_info_tool.dart';
export 'src/dev_rig.dart';
export 'src/network/explorer/json_explorer.dart';
export 'src/network/network_session_summary.dart';
export 'src/network/screens/inspector_screen.dart';
export 'src/network/screens/request_details.dart' show NetworkRequestDetails;
export 'src/network_tool.dart';

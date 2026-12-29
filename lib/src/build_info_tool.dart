import 'dart:async';

import 'package:flutter/material.dart';

import 'app/dev_rig_build.dart';
import 'app/dev_rig_tool.dart';
import 'build_info/build_info_page.dart';

/// Shows what is installed and running: app version, build mode, Flutter and
/// Dart versions, device and screen.
class BuildInfoTool extends DevRigTool {
  /// [details] adds rows of your own, such as a Git commit or the API that the
  /// app talks to. Empty values show as "Not set".
  BuildInfoTool({
    super.title = 'Build info',
    super.icon = Icons.info_outline,
    FutureOr<Map<String, String>> Function()? details,
  }) : super.page(
         // See NetworkTool for why this checks the flag again.
         builder: (_) => devRigEnabled
             ? BuildInfoPage(details: details)
             : const SizedBox.shrink(),
       );
}

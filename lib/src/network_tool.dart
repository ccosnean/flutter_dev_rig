import 'package:flutter/material.dart';

import 'app/dev_rig_build.dart';
import 'app/dev_rig_tool.dart';
import 'dev_rig.dart';
import 'network/analysis/analysis.dart';
import 'network/screens/inspector_screen.dart';

/// Opens the network inspector on the requests in [DevRig.session].
class NetworkTool extends DevRigTool {
  NetworkTool({
    super.title = 'Network',
    super.icon = Icons.swap_vert,
    List<EndpointRule> endpointRules = const [],
  }) : super.page(
         // Without the check, mentioning this tool in an app would keep the
         // Flutter widgets the inspector uses in native production builds.
         builder: (_) => devRigEnabled
             ? NetworkInspectorScreen(
                 session: DevRig.session,
                 endpointRules: endpointRules,
               )
             : const SizedBox.shrink(),
       );
}

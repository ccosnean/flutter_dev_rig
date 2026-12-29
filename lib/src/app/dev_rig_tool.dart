import 'dart:async';

import 'package:flutter/material.dart';

/// A button on the Dev Rig page. Built-in and custom tools look the same.
class DevRigTool {
  /// Runs [onTap] when the button is tapped.
  const DevRigTool({
    required this.title,
    required this.icon,
    required this.onTap,
  });

  /// Opens the page returned by [builder] inside Dev Rig.
  DevRigTool.page({
    required this.title,
    required this.icon,
    required WidgetBuilder builder,
  }) : onTap = ((context) =>
           Navigator.of(context)
               .push(MaterialPageRoute<void>(builder: builder)));

  final String title;
  final IconData icon;

  /// Receives the context of the Dev Rig page, not of your app. Use it to show
  /// dialogs, snack bars or pages inside Dev Rig.
  final FutureOr<void> Function(BuildContext context) onTap;
}

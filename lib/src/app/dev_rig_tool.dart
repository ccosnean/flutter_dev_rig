import 'dart:async';

import 'package:flutter/material.dart';

/// An item in the list Dev Rig opens on. Built-in and custom tools look the same.
class DevRigTool {
  /// Runs [onTap] when the item is tapped.
  const DevRigTool({
    required this.title,
    required this.icon,
    required this.onTap,
  }) : opensPage = false;

  /// Opens the page returned by [builder] inside Dev Rig.
  DevRigTool.page({
    required this.title,
    required this.icon,
    required WidgetBuilder builder,
  }) : opensPage = true,
       onTap = ((context) =>
           Navigator.of(context)
               .push(MaterialPageRoute<void>(builder: builder)));

  final String title;
  final IconData icon;

  /// Whether it was made with [DevRigTool.page]. Those have an arrow.
  final bool opensPage;

  /// Receives the context of the Dev Rig page, not of your app. Use it to show
  /// dialogs, snack bars or pages inside Dev Rig.
  final FutureOr<void> Function(BuildContext context) onTap;
}

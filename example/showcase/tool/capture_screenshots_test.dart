import 'dart:io';
import 'dart:ui' as ui;

import 'package:app_network_showcase/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Explicit documentation capture tool, outside the default test suite.
/// APPNETWORK_FLUTTER_ROOT points at an installed SDK with material_fonts.
void main() {
  testWidgets('capture actual showcase widgets with real SDK fonts', (
    tester,
  ) async {
    final sdk = Platform.environment['APPNETWORK_FLUTTER_ROOT'];
    if (sdk == null) {
      throw StateError(
        'Set APPNETWORK_FLUTTER_ROOT to the installed Flutter SDK.',
      );
    }
    await tester.runAsync(() async {
      final fonts = '$sdk/bin/cache/artifacts/material_fonts';
      Future<ByteData> bytes(String path) async =>
          ByteData.sublistView(await File(path).readAsBytes());
      await (FontLoader('Roboto')
            ..addFont(bytes('$fonts/Roboto-Regular.ttf'))
            ..addFont(bytes('$fonts/Roboto-Bold.ttf')))
          .load();
      final mono = File('/System/Library/Fonts/Menlo.ttc');
      await (FontLoader('monospace')..addFont(
            bytes(
              await mono.exists() ? mono.path : '$fonts/Roboto-Regular.ttf',
            ),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(bytes('$fonts/MaterialIcons-Regular.otf'))).load();
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: key, child: const AppNetworkShowcase()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('/catalog/products').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('JSON actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expand all'));
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        final destination = File('../../docs/images/$name.png');
        await destination.parent.create(recursive: true);
        await destination.writeAsBytes(data.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    }

    await capture('inspector-desktop-dark');
    await tester.tap(find.text('Request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Headers (3)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Decode JWT'));
    await tester.pumpAndSettle();
    await capture('inspector-jwt');
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Response'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Use light theme'));
    await tester.pumpAndSettle();
    await capture('inspector-desktop-light');
    await tester.tap(find.byTooltip('Use dark theme'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await capture('inspector-mobile-list');
    await tester.tap(find.text('/catalog/products').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('JSON actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expand all'));
    await tester.pumpAndSettle();
    await capture('inspector-mobile-detail');
  });
}

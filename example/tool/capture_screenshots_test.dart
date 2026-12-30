import 'dart:io';
import 'dart:ui' as ui;

import 'package:dev_rig_showcase/demo_session.dart';
import 'package:dev_rig_showcase/main.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

/// Explicit documentation capture tool, outside the default test suite.
/// DEV_RIG_FLUTTER_ROOT points at an installed SDK with material_fonts.
void main() {
  testWidgets('capture the actual pages with real SDK fonts', (tester) async {
    final sdk = Platform.environment['DEV_RIG_FLUTTER_ROOT'];
    if (sdk == null) {
      throw StateError(
        'Set DEV_RIG_FLUTTER_ROOT to the installed Flutter SDK.',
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
    // Tests draw shadows as black outlines by default.
    debugDisableShadows = false;
    final key = GlobalKey();
    // For pictures from a phone, see tools/take_screenshots.sh.
    Future<void> capture(String name) async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        // Phone pages are sharp enough to read when pub.dev shows them larger.
        final image = await boundary.toImage(
          pixelRatio: boundary.size.width < 1000 ? 2 : 1,
        );
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        final destination = File('../docs/images/$name.png');
        await destination.parent.create(recursive: true);
        await destination.writeAsBytes(data.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    }

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> scroll(double distance) async {
      await tester.drag(
        find.byType(CustomScrollView).hitTestable().first,
        Offset(0, -distance),
      );
      await tester.pumpAndSettle();
    }

    final clock = DemoClock();
    final session = NetworkSession(
      captureEnabled: true,
      clock: clock.now,
      redactionPolicy: const RedactionPolicy.none(),
    );
    addTearDown(session.close);
    loadDemoSession(session, clock: clock);
    Future<void> showNetwork(ThemeMode mode) async {
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: DevRigTheme.light(),
            darkTheme: DevRigTheme.dark(),
            themeMode: mode,
            home: NetworkInspectorScreen(
              session: session,
              endpointRules: demoEndpointRules,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await showNetwork(ThemeMode.dark);
    final list = find.byType(CustomScrollView).first;
    final product = find.text('/v1/products/sku_1042');
    await tester.dragUntilVisible(product, list, const Offset(0, -120));
    await tester.pumpAndSettle();
    await tap(product);
    await tester.drag(list, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await capture('inspector-desktop-dark');
    await showNetwork(ThemeMode.light);
    await capture('inspector-desktop-light');
    await showNetwork(ThemeMode.dark);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tap(find.byTooltip('Show as'));
    await tap(find.text('Endpoints'));
    await capture('inspector-mobile-endpoints');
    await tap(find.text('Timeline'));
    await tap(find.byTooltip('Close views'));

    await tester.dragUntilVisible(
      product.hitTestable(),
      find.byType(CustomScrollView),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    await tap(product);
    await capture('inspector-mobile-detail');
    await scroll(260);
    await tap(find.textContaining('"variants": [').hitTestable());
    await capture('inspector-mobile-selection');

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    // Room for a status bar, where the app is visible behind Dev Rig.
    tester.view.padding = const FakeViewPadding(top: 54);
    addTearDown(tester.view.resetPadding);
    WidgetsApp.debugAllowBannerOverride = false;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: DevRig(
          tools: () => [
            NetworkTool(endpointRules: demoEndpointRules),
            BuildInfoTool(),
            DevRigTool(
              title: 'Clear cache',
              icon: Icons.delete_outline,
              onTap: (_) {},
            ),
            DevRigTool(
              title: 'Feature flags',
              icon: Icons.flag_outlined,
              onTap: (_) {},
            ),
            DevRigTool(
              title: 'Switch user',
              icon: Icons.people_outline,
              onTap: (_) {},
            ),
          ],
          child: ExampleApp(dio: Dio()),
        ),
      ),
    );
    DevRig.open();
    await tester.pumpAndSettle();
    await capture('tools-page');
    WidgetsApp.debugAllowBannerOverride = true;
    debugDisableShadows = true;
  });
}

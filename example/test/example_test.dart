import 'package:dev_rig_showcase/main.dart' as example;
import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the app plays the demo, and five taps open Dev Rig', (
    tester,
  ) async {
    Future<void> openDevRig() async {
      for (var i = 0; i < 5; i++) {
        await tester.tapAt(const Offset(60, 500));
      }
      // The first frame starts the animation of the sheet.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    example.main();
    await tester.pumpAndSettle();
    final play = find.widgetWithText(FilledButton, 'Play demo');
    expect(tester.widget<FilledButton>(play).enabled, devRigEnabled);
    if (!devRigEnabled) {
      await openDevRig();
      expect(find.text('Network'), findsNothing);
      return;
    }

    await tester.tap(play);
    await tester.pump();
    expect(find.text('Playing…'), findsOne);
    await openDevRig();
    // Only tools that do something.
    expect(find.text('Play demo'), findsNothing);
    await tester.tap(find.text('Build info'));
    await tester.pumpAndSettle();
    expect(find.text('Git commit'), findsOne);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Network'));
    // The calls keep arriving while the inspector is open.
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('27 requests'), findsOne);
  });
}

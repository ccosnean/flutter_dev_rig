import 'package:dev_rig_showcase/showcase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'showcase loads synthetic traffic, changes theme, pauses and clears',
    (tester) async {
      await tester.pumpWidget(const DevRigShowcase());
      await tester.pumpAndSettle();
      expect(find.text('27 requests'), findsOneWidget);
      await tester.tap(find.byTooltip('Use light theme'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Use dark theme'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause capture'));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
      await tester.tap(find.byTooltip('Session actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear session'));
      await tester.pumpAndSettle();
      expect(find.text('0 requests'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('showcase can start empty without opening a network connection', (
    tester,
  ) async {
    await tester.pumpWidget(const DevRigShowcase(loadSamples: false));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for traffic'), findsOneWidget);
    await tester.tap(find.byTooltip('Showcase traffic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play the demo session (synthetic)'));
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('27 requests'), findsOneWidget);
  });
}

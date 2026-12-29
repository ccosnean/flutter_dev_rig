import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_dev_rig/src/build_info/build_facts.dart';
import 'package:flutter_dev_rig/src/build_info/build_info_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  final copied = <String>[];
  setUp(() {
    copied.clear();
    PackageInfo.setMockInitialValues(
      appName: 'Shop',
      packageName: 'example.shop',
      version: '2.4.1',
      buildNumber: '87',
      buildSignature: '',
      installerStore: 'com.android.vending',
      installTime: DateTime(2026, 12, 1, 9, 30),
    );
  });

  Future<void> open(
    WidgetTester tester, {
    Map<String, String> Function()? details,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: DevRigTheme.light(),
        home: BuildInfoPage(details: details),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('shows the app, your own details and nothing empty', (
    tester,
  ) async {
    await open(tester, details: () => {'Git commit': 'bd5153c', 'API': ''});
    expect(find.text('2.4.1 (87)'), findsOneWidget);
    expect(find.text('example.shop'), findsOneWidget);
    expect(find.text('Google Play (com.android.vending)'), findsOneWidget);
    expect(find.text('2026-12-01 09:30:00'), findsOneWidget);
    expect(find.text('bd5153c'), findsOneWidget);
    expect(find.text('Not set'), findsOneWidget);
    expect(find.text('Signing certificate'), findsNothing);
  });

  testWidgets('copies a row, or everything', (tester) async {
    await open(tester);
    await tap(tester, find.text('example.shop'));
    await tap(tester, find.text('Copy value'));
    expect(copied.single, 'example.shop');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    await tap(tester, find.text('Copy all'));
    expect(copied.last, startsWith('App\nName: Shop\nVersion: 2.4.1\n'));
    for (final line in [
      '\n\nBuild\nMode: Debug\nCompiler: JIT, with hot reload\n',
      '\nDev Rig: $devRigVersion\n',
      '\n\nDevice\nSystem: ',
      '\n\nScreen\nWindow: 390 × 844\n',
    ]) {
      expect(copied.last, contains(line));
    }
  });

  testWidgets('only the title stays while scrolling', (tester) async {
    await open(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Build info').hitTestable(), findsOneWidget);
    expect(find.text('2.4.1 (87)').hitTestable(), findsNothing);
    await tap(tester, find.text('Build info'));
    expect(find.text('2.4.1 (87)').hitTestable(), findsOneWidget);
  });

  testWidgets('details that fail do not hide the rest', (tester) async {
    await open(tester, details: () => throw StateError('no flags'));
    expect(find.textContaining('no flags'), findsOneWidget);
    expect(find.text('example.shop'), findsOneWidget);
  });

  for (final (size, scale) in [
    (const Size(320, 568), 2.0),
    (const Size(844, 390), 2.0),
    (const Size(1440, 900), 1.0),
  ]) {
    testWidgets('fits ${size.width}×${size.height} at $scale× text', (
      tester,
    ) async {
      await open(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  test('time zones west of Greenwich and with half hours', () {
    expect(utcOffset(const Duration(hours: -3, minutes: -30)), 'UTC-03:30');
    expect(utcOffset(const Duration(hours: 5, minutes: 45)), 'UTC+05:45');
    expect(utcOffset(Duration.zero), 'UTC+00:00');
  });

  test('the version in the code matches pubspec.yaml', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('\nversion: $devRigVersion\n'),
    );
  });
}

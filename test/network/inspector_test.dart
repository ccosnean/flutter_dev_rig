import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late NetworkSession session;
  setUp(() => session = NetworkSession(captureEnabled: true));
  tearDown(() => session.close());

  String add({String path = '/items/1', int code = 200, int elapsedMs = 100}) {
    final id = session.startRequest(
      RequestSnapshot(
        method: 'GET',
        uri: Uri.parse('https://example.test$path?token=secret'),
        headers: {
          'Authorization': ['Bearer hidden-token'],
        },
      ),
    )!;
    session.completeRequest(
      id,
      elapsed: Duration(milliseconds: elapsedMs),
      response: ResponseSnapshot(
        statusCode: code,
        body: BodyPreview(
          kind: BodyKind.json,
          text: '{"nested":{"items":[{"name":"Ada","password":"hidden-secret"}]},"token":"eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJkZW1vIn0.signature"}',
        ),
      ),
      failure: code >= 400
          ? const FailureSnapshot(category: FailureCategory.response)
          : null,
    );
    return id;
  }

  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(1280, 900),
    bool dark = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? DevRigTheme.dark() : DevRigTheme.light(),
        home: NetworkInspectorScreen(session: session),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final dark in [false, true]) {
    testWidgets(
      'desktop details, JSON and copy work in ${dark ? 'dark' : 'light'} theme',
      (tester) async {
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied =
                  (call.arguments as Map<Object?, Object?>)['text']! as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        final id = add();
        await show(tester, dark: dark);
        expect(find.text('Every request has a story.'), findsOneWidget);
        await tester.tap(find.byKey(ValueKey(id)));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('"name": "Ada"', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.text('Sensitive content redacted or omitted'),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Copy request'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy redacted cURL'));
        await tester.pumpAndSettle();
        expect(copied, contains('curl'));
        expect(copied, isNot(contains('hidden-token')));
        expect(copied, isNot(contains('secret')));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'mobile uses Navigator and handles eviction while viewing details',
    (tester) async {
      final id = add();
      await show(tester, size: const Size(390, 844));
      await tester.tap(find.byKey(ValueKey(id)));
      await tester.pumpAndSettle();
      expect(find.byType(NetworkRequestDetails), findsOneWidget);
      session.clear();
      await tester.pumpAndSettle();
      expect(find.text('This request was cleared or evicted.'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Waiting for traffic'), findsOneWidget);
    },
  );

  testWidgets(
    'empty, pending, paused, no-results, filters and grouping remain functional',
    (tester) async {
      await show(tester);
      expect(find.text('Waiting for traffic'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause capture'));
      await tester.pumpAndSettle();
      expect(find.text('Capture is paused'), findsOneWidget);
      await tester.tap(find.byTooltip('Resume capture'));
      await tester.pumpAndSettle();
      final id = add(code: 500);
      add(path: '/items/2');
      session.startRequest(
        RequestSnapshot(
          method: 'GET',
          uri: Uri.parse('https://example.test/pending'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('5xx'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey(id)), findsOneWidget);
      expect(find.text('/items/2'), findsNothing);
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'nothing');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text('No matching requests'), findsOneWidget);
      await tester.tap(find.text('Reset filters').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show as'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Endpoints'));
      await tester.pumpAndSettle();
      expect(find.text('GET /items/2'), findsOneWidget);
      await tester.tap(find.text('Paths'));
      await tester.pumpAndSettle();
      expect(find.text('example.test'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('slow duration is adjustable and composes with the query', (
    tester,
  ) async {
    final quick = add(path: '/quick', elapsedMs: 600);
    final slow = add(path: '/slow', elapsedMs: 1500);
    await show(tester);
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('500 ms'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 2 requests'), findsWidgets);
    await tester.tap(find.text('1 s'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey(quick)), findsNothing);
    expect(find.byKey(ValueKey(slow)), findsOneWidget);
    await tester.tap(find.text('≥ 1 s'));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey(quick)), findsOneWidget);
  });

  testWidgets(
    'long paths preserve the suffix with a full sanitized URL tooltip',
    (tester) async {
      const path = '/catalog/collections/summer/products/details/sku_1042';
      add(path: path);
      await show(tester);
      final labels = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? '');
      expect(
        labels.any((text) => text.contains('…') && text.endsWith('sku_1042')),
        isTrue,
      );
      expect(
        find.byTooltip('https://example.test$path?token=%3CREDACTED%3E'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('large text on a 320 pixel phone has no overflow', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final id = add();
    await show(tester, size: const Size(320, 800));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(ValueKey(id)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('transport errors fit a narrow phone at large text scale', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final id = session.startRequest(
      RequestSnapshot(
        method: 'DELETE',
        uri: Uri.parse('https://example.test/items/1'),
      ),
    )!;
    session.completeRequest(
      id,
      failure: const FailureSnapshot(category: FailureCategory.connection),
    );
    await show(tester, size: const Size(320, 800));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('DELETE'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(NetworkRequestDetails), findsOneWidget);
    expect(find.text('No response'), findsWidgets);
  });

  testWidgets('JSON search reveals descendants and JWT actions stay safe', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: DevRigTheme.dark(),
        home: const Scaffold(
          body: JsonExplorer(
            text: '{"nested":{"a.b":[{"needle":"value"}]},"accessToken":"<REDACTED:JWT>"}',
          ),
        ),
      ),
    );
    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'needle');
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);
    expect(find.textContaining('needle', findRichText: true), findsWidgets);
    await tester.tap(find.textContaining('accessToken', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('Decode'), findsNothing);
    await tester.tap(find.text('About token'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Claims are not retained'), findsOneWidget);
    expect(find.textContaining('Decode'), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Claims are not retained'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large JSON builds lazy rows and search reaches the final item', (
    tester,
  ) async {
    final data = jsonEncode(
      List.generate(1500, (index) => {'name': 'item-$index'}),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: JsonExplorer(text: data)),
      ),
    );
    expect(find.byType(RichText).evaluate().length, lessThan(100));
    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'item-1499');
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pumpAndSettle();
    expect(find.textContaining('item-1499', findRichText: true), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'JSON arrow navigation and keyboard copy act on the selected node',
    (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<Object?, Object?>)['text']! as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: JsonExplorer(text: '{"one":1,"two":2}')),
        ),
      );
      await tester.tap(find.textContaining('"one": 1', findRichText: true));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(copied, '2');
    },
  );
}

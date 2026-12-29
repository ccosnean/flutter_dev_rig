import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late NetworkSession session;
  setUp(() => session = NetworkSession(captureEnabled: true));
  tearDown(() => session.close());

  String add(
    String path, {
    String method = 'GET',
    String host = 'example.test',
    int code = 200,
  }) {
    final id = session.startRequest(
      RequestSnapshot(method: method, uri: Uri.parse('https://$host$path')),
    )!;
    session.completeRequest(
      id,
      elapsed: const Duration(milliseconds: 120),
      response: ResponseSnapshot(
        statusCode: code,
        body: BodyPreview(
          kind: BodyKind.json,
          text: '{"note":"body of $path"}',
        ),
      ),
    );
    return id;
  }

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        theme: DevRigTheme.light(),
        home: NetworkInspectorScreen(session: session),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> scroll(WidgetTester tester, double distance) async {
    await tester.dragFrom(const Offset(200, 500), Offset(0, -distance));
    await tester.pumpAndSettle();
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tapAt(const Offset(200, 10));
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, Finder finder) =>
      tester.getTopLeft(finder).dy;

  testWidgets('everything but the title scrolls', (tester) async {
    for (var i = 0; i < 40; i++) {
      add('/items/$i');
    }
    await open(tester);
    expect(find.text('40 requests').hitTestable(), findsOneWidget);
    await scroll(tester, 500);
    expect(find.text('40 requests').hitTestable(), findsNothing);
    final title = find.text('Network activity').hitTestable();
    expect(top(tester, title), lessThan(52));

    await tap(tester, title);
    expect(find.text('40 requests').hitTestable(), findsOneWidget);
  });

  testWidgets('a tap on the iOS status bar scrolls to the top', (tester) async {
    for (var i = 0; i < 40; i++) {
      add('/items/$i');
    }
    await open(tester);
    tester.view.padding = const FakeViewPadding(top: 47);
    await tester.pumpAndSettle();
    await scroll(tester, 500);
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.statusBar.name,
      SystemChannels.statusBar.codec.encodeMethodCall(
        const MethodCall('handleScrollToTop'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.text('40 requests').hitTestable(), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('filters live in a sheet and show as tags', (tester) async {
    add('/ok');
    add('/missing', code: 404);
    add('/broken', code: 500, host: 'other.test');
    await open(tester);
    expect(find.text('4xx'), findsNothing);

    await tap(tester, find.byTooltip('Filters'));
    expect(find.text('Method'), findsNothing, reason: 'only GET is used');
    await tap(tester, find.text('4xx'));
    await tap(tester, find.text('5xx'));
    expect(find.text('2 of 3 requests'), findsWidgets);
    await closeSheet(tester);
    expect(find.text('/ok'), findsNothing);
    expect(find.text('Filter 2'), findsOneWidget);

    await tap(tester, find.byTooltip('Remove filter 5xx'));
    expect(find.text('/missing'), findsOneWidget);
    expect(find.text('/broken'), findsNothing);
    await tap(tester, find.byTooltip('Filters'));
    await tap(tester, find.text('Reset'));
    await closeSheet(tester);
    expect(find.text('3 requests'), findsOneWidget);
  });

  testWidgets('tags scroll from edge to edge', (tester) async {
    for (final host in ['a', 'b', 'c']) {
      add('/', host: 'a-rather-long-host-name-$host.example.test');
    }
    await open(tester);
    await tap(tester, find.byTooltip('Filters'));
    for (final host in ['a', 'b', 'c']) {
      await tap(tester, find.textContaining('name-$host.example.test').last);
    }
    await closeSheet(tester);
    final scrollView = find.byType(SingleChildScrollView);
    expect(tester.getRect(scrollView).left, 0);
    expect(tester.getRect(scrollView).right, 390);
    await tester.drag(scrollView, const Offset(-900, 0));
    await tester.pumpAndSettle();
    expect(find.text('Reset filters').hitTestable(), findsOneWidget);
  });

  testWidgets('views change the shape of the list behind the bar', (
    tester,
  ) async {
    for (var i = 0; i < 30; i++) {
      add('/items/${i % 3}');
    }
    await open(tester);
    expect(find.text('Timeline'), findsOneWidget);
    await tap(tester, find.byTooltip('Show as'));
    await tap(tester, find.text('Endpoints'));
    expect(find.text('GET /items/2'), findsOneWidget);
    // Stays open to compare.
    await tap(tester, find.text('Paths'));
    expect(find.text('example.test'), findsOneWidget);
    expect(find.text('30 requests'), findsOneWidget);
    await tap(tester, find.text('Collapse all'));
    expect(find.text('/items'), findsNothing);
    await tap(tester, find.text('Expand all'));
    await scroll(tester, 100);
    expect(find.text('Show as'), findsNothing);
    expect(find.text('Paths'), findsOneWidget);
  });

  testWidgets('new requests do not move the ones being read', (tester) async {
    for (var i = 0; i < 40; i++) {
      add('/items/$i');
    }
    await open(tester);
    await scroll(tester, 600);
    final row = find.text('/items/25').hitTestable();
    final before = top(tester, row);
    for (var i = 0; i < 5; i++) {
      add('/new/$i');
    }
    await tester.pumpAndSettle();
    expect(top(tester, row), before);

    // At the top, new requests are what you're waiting for.
    await tap(tester, find.text('Network activity'));
    add('/newest');
    await tester.pumpAndSettle();
    expect(find.text('/newest').hitTestable(), findsOneWidget);
  });

  testWidgets('changing the view keeps the request at the top', (tester) async {
    for (var i = 0; i < 40; i++) {
      add('/items/$i');
    }
    await open(tester);
    await scroll(tester, 600);
    final before = top(tester, find.text('/items/27').hitTestable());
    await tap(tester, find.byTooltip('Show as'));
    await tap(tester, find.text('Endpoints'));
    expect(
      (top(tester, find.text('GET /items/27').hitTestable()) - before).abs(),
      lessThan(160),
    );
  });

  testWidgets('a search stays when its field closes', (tester) async {
    add('/apples');
    add('/pears');
    await open(tester);
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'apples');
    // Leaving the field doesn't wait for the pause in typing.
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('apples'), findsOneWidget);
    expect(find.text('/pears'), findsNothing);

    await tap(tester, find.byTooltip('Search'));
    await tap(tester, find.byTooltip('Clear search'));
    expect(find.text('/pears'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
  });

  testWidgets('search is ready to type in', (tester) async {
    Future<void> shortcut() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    add('/apples');
    add('/pears');
    await open(tester);
    await tap(tester, find.byTooltip('Search'));
    // Unlike the tester's enterText, these don't focus the field.
    expect(tester.testTextInput.isVisible, isTrue);
    tester.testTextInput.enterText('apples');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('/pears'), findsNothing);

    await shortcut();
    expect(tester.testTextInput.isVisible, isTrue);
    await tap(tester, find.byTooltip('Clear search'));
    expect(find.text('/pears'), findsOneWidget);
    await shortcut();
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('resetting filters empties the open search field', (
    tester,
  ) async {
    add('/apples');
    await open(tester);
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'nothing');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Reset filters'));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('/apples'), findsOneWidget);
  });

  testWidgets(
    'bodies can be searched without leaving the field',
    (tester) async {
      add('/apples');
      add('/pears');
      await open(tester);
      await tap(tester, find.byTooltip('Search'));
      await tester.enterText(find.byType(TextField), 'body of /pears');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text('No matching requests'), findsOneWidget);
      await tester.tap(find.text('Bodies'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('/pears'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    }),
  );

  testWidgets('keyboard selection scrolls into view on a desktop', (
    tester,
  ) async {
    for (var i = 0; i < 40; i++) {
      add('/items/$i');
    }
    await open(tester, size: const Size(1280, 800));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    for (var i = 0; i < 25; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    final row = find.text('/items/15').hitTestable();
    expect(row, findsWidgets);
    expect(tester.getBottomLeft(row.first).dy, lessThan(800 - 60));
    for (var i = 0; i < 25; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(find.text('/items/39').hitTestable(), findsWidgets);
  });

  testWidgets('the list keeps its place when the window becomes wide', (
    tester,
  ) async {
    for (var i = 0; i < 40; i++) {
      add('/items/$i');
    }
    await open(tester);
    await scroll(tester, 600);
    final before = top(tester, find.text('/items/25').hitTestable());
    tester.view.physicalSize = const Size(1280, 844);
    await tester.pumpAndSettle();
    expect(find.text('Every request has a story.'), findsOneWidget);
    expect(top(tester, find.text('/items/25').hitTestable()), before);
  });

  testWidgets('long methods are not cut off', (tester) async {
    add('/items/1', method: 'DELETE');
    await open(tester);
    final text = tester.renderObject<RenderParagraph>(find.text('DELETE'));
    expect(text.didExceedMaxLines, isFalse);
  });

  testWidgets('a group without finished calls has no average', (tester) async {
    session.startRequest(
      RequestSnapshot(
        method: 'GET',
        uri: Uri.parse('https://example.test/stream'),
      ),
    );
    await open(tester);
    await tap(tester, find.byTooltip('Show as'));
    await tap(tester, find.text('Endpoints'));
    expect(find.text('example.test'), findsOneWidget);
    expect(find.textContaining('avg'), findsNothing);
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(844, 390), 2.0),
    (const Size(390, 844), 1.3),
  ]) {
    testWidgets('fits ${size.width}×${size.height} at $scale× text', (
      tester,
    ) async {
      add('/a/long/path/to/some/deeply/nested/resource?with=a&long=query');
      add('/a/long/path', method: 'OPTIONS', code: 503);
      add('/a/long/path/to/x', method: 'DELETE');
      final failed = session.startRequest(
        RequestSnapshot(
          method: 'PATCH',
          uri: Uri.parse('https://example.test/a/long/path/to/some/thing'),
        ),
      )!;
      session.completeRequest(
        failed,
        failure: const FailureSnapshot(category: FailureCategory.connection),
      );
      session.startRequest(
        RequestSnapshot(
          method: 'GET',
          uri: Uri.parse('https://example.test/a/long/path/to/some'),
        ),
      );
      await open(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);
      for (final view in ['Endpoints', 'Paths']) {
        await tap(tester, find.byTooltip('Show as'));
        await tap(tester, find.text(view));
        expect(tester.takeException(), isNull);
        await tester.dragFrom(
          Offset(size.width / 2, size.height / 2),
          const Offset(0, -200),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tap(tester, find.byTooltip('Search'));
      expect(tester.takeException(), isNull);
      await tap(tester, find.byTooltip('Clear search'));
      await tap(tester, find.byTooltip('Filters'));
      expect(tester.takeException(), isNull);
    });
  }
}

import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_dev_rig/src/network/explorer/json_lines.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late NetworkSession session;
  late List<String> copied;

  setUp(() {
    copied = [];
    session = NetworkSession(
      captureEnabled: true,
      redactionPolicy: const RedactionPolicy.none(),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });
  tearDown(() {
    session.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  String start() => session.startRequest(
    RequestSnapshot(
      method: 'GET',
      uri: Uri.parse('https://example.test/items?page=1'),
      headers: {
        'accept': ['application/json'],
      },
    ),
  )!;

  void complete(String id, {int items = 60}) => session.completeRequest(
    id,
    response: ResponseSnapshot(
      statusCode: 200,
      headers: {
        'server': ['nginx'],
        'content-type': ['application/json'],
        'vary': ['Origin'],
      },
      body: BodyPreview(
        kind: BodyKind.json,
        text: jsonEncode([
          for (var i = 0; i < items; i++) {'id': i, 'name': 'item-$i'},
        ]),
      ),
    ),
  );

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    int? items = 60,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 47, bottom: 34);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final id = start();
    if (items != null) complete(id, items: items);
    await tester.pumpWidget(
      MaterialApp(
        theme: DevRigTheme.dark(),
        home: NetworkInspectorScreen(session: session),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(id)));
    await tester.pumpAndSettle();
  }

  Finder line(String text) =>
      find.textContaining(text, findRichText: true).hitTestable();
  Finder url() => find.text('https://example.test/items?page=1').hitTestable();
  double top(WidgetTester tester, Finder finder) =>
      tester.getTopLeft(finder).dy;

  Future<void> scroll(WidgetTester tester, double distance) async {
    await tester.dragFrom(const Offset(200, 500), Offset(0, -distance));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('Find is ready to type in after a line was selected', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, line('item-3'));
    await tap(tester, find.byTooltip('Clear selection'));
    await tap(tester, find.text('Find').hitTestable());
    // Unlike the tester's enterText, these don't focus the field.
    expect(tester.testTextInput.isVisible, isTrue);
    tester.testTextInput.enterText('item-7');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);
    await tap(tester, find.byTooltip('Close search'));

    await tap(tester, line('item-7'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('scrolling leaves only the tabs, with a way back', (
    tester,
  ) async {
    await open(tester);
    expect(url(), findsOneWidget);
    final before = top(tester, find.text('Response').hitTestable());

    await scroll(tester, 400);
    expect(url(), findsNothing);
    final tabs = find.text('Response').hitTestable();
    expect(tabs, findsOneWidget);
    expect(top(tester, tabs), lessThan(before));
    expect(top(tester, tabs), lessThan(47 + 48));
    expect(line('item-3'), findsOneWidget);

    // A tap on the current tab goes back up.
    await tap(tester, tabs);
    expect(url(), findsOneWidget);

    await scroll(tester, 400);
    await tap(tester, find.byTooltip('Back').hitTestable());
    expect(find.byType(NetworkRequestDetails), findsNothing);
  });

  testWidgets('swiping changes tabs and keeps the scroll position', (
    tester,
  ) async {
    await open(tester);
    await scroll(tester, 700);
    final row = line('item-6').first;
    final before = top(tester, row);

    await tester.fling(row, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Total').hitTestable(), findsOneWidget);
    expect(url(), findsNothing, reason: 'the header stays collapsed');

    await tester.flingFrom(const Offset(100, 500), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(top(tester, line('item-6').first), before);

    await tester.flingFrom(const Offset(100, 500), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Query parameters').hitTestable(), findsOneWidget);
  });

  testWidgets('the header stands still while tabs change under it', (
    tester,
  ) async {
    await open(tester);
    await scroll(tester, 40);
    final before = tester.getTopLeft(url());
    final gesture = await tester.startGesture(const Offset(300, 500));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      // Each page paints the half of the header it covers.
      for (final element
          in find.text('https://example.test/items?page=1').evaluate()) {
        final box = element.renderObject! as RenderBox;
        expect(
          (box.localToGlobal(Offset.zero) - before).distance,
          lessThan(.01),
        );
      }
    }
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a swipe from the left edge goes back on iOS', (tester) async {
    await open(tester);
    await tester.flingFrom(const Offset(4, 500), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(NetworkRequestDetails), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('short bodies can also scroll the header away', (tester) async {
    await open(tester, items: 1);
    await scroll(tester, 400);
    expect(url(), findsNothing);
    expect(find.text('Response').hitTestable(), findsOneWidget);
  });

  testWidgets('headers are selected by row and copied from the bar', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.text('Headers').hitTestable());
    await tap(tester, line('server: nginx'));
    await tap(tester, find.text('Copy value'));
    expect(copied.single, 'nginx');
    expect(find.text('Copied value'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Find'), findsOneWidget);

    await tap(tester, line('server: nginx'));
    await tap(tester, find.text('Copy line'));
    expect(copied.last, 'server: nginx');
    await tap(tester, line('server: nginx'));
    await tap(tester, line('vary: Origin'));
    expect(find.text('vary'), findsOneWidget);
    await tester.longPress(line('server: nginx'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Copy 2 rows'));
    expect(copied.last, 'server: nginx\nvary: Origin');

    await tap(tester, line('vary: Origin'));
    await tap(tester, find.text('More'));
    await tap(tester, find.text('Select all'));
    await tap(tester, find.text('Copy 3 rows'));
    expect(copied.last, startsWith('content-type: application/json\n'));
  });

  testWidgets('headers and JSON are never selected together', (tester) async {
    await open(tester);
    await tap(tester, find.text('Headers').hitTestable());
    await tap(tester, line('server: nginx'));
    expect(find.text('server'), findsOneWidget);
    await tap(tester, line('"id": 0'));
    expect(find.text('server'), findsNothing);
    expect(find.text(r'$[0].id'), findsOneWidget);
  });

  testWidgets('tapping an object selects and copies all of it', (tester) async {
    await open(tester);
    await tap(tester, line('{').first);
    await tap(tester, find.text('Copy object'));
    expect(jsonDecode(copied.single), {'id': 0, 'name': 'item-0'});
  });

  testWidgets('holding and dragging selects a range and scrolls at the edge', (
    tester,
  ) async {
    await open(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(line('item-1').first),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Copy line'), findsOneWidget);
    await gesture.moveTo(const Offset(200, 780));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    final label = tester
        .widget<Text>(find.textContaining(RegExp(r'^Copy \d+ lines$')))
        .data!;
    expect(int.parse(label.split(' ')[1]), greaterThan(40));
    await tap(tester, find.text(label));
    expect(copied.single, startsWith('  "name": "item-1"\n},'));
  });

  testWidgets('a cancelled touch ends the range', (tester) async {
    await open(tester);
    final position = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(CustomScrollView).hitTestable(),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    final gesture = await tester.startGesture(
      tester.getCenter(line('item-1').first),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(const Offset(200, 780));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(position.pixels, greaterThan(0));
    await gesture.cancel();
    await tester.pump();
    final stopped = position.pixels;
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(position.pixels, stopped);
  });

  testWidgets('the bar never covers the last row', (tester) async {
    await open(tester);
    for (var i = 0; i < 12; i++) {
      await scroll(tester, 700);
    }
    await tap(tester, line('item-59'));
    expect(
      tester.getBottomLeft(line('item-59').first).dy,
      lessThan(top(tester, find.text(r'$[59].name'))),
    );
    final last = find.text(']', findRichText: true).hitTestable();
    expect(
      tester.getBottomLeft(last).dy,
      lessThan(top(tester, find.text(r'$[59].name'))),
    );
  });

  testWidgets('a row under the bar moves up when it is selected', (
    tester,
  ) async {
    await open(tester);
    await tester.tapAt(const Offset(60, 800));
    await tester.pumpAndSettle();
    final bar = top(tester, find.byTooltip('Clear selection'));
    final selected = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.selected == true,
    );
    expect(selected, findsWidgets);
    expect(tester.getRect(selected.first).top, lessThan(bar));
  });

  testWidgets('a mouse selects like a desktop list', (tester) async {
    await open(tester, size: const Size(1280, 900));
    Future<void> click(String text) async {
      await tester.tap(line(text).first, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }

    await click('"id": 0');
    await click('"id": 1');
    expect(find.text(r'$[1].id'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await click('"id": 2');
    expect(find.text('Copy 5 lines'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('Copy 6 lines'), findsOneWidget);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Clear selection'), findsNothing);
  });

  testWidgets('screen readers can select and collapse rows', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^\$\[0\]\.name: ')));
    await tester.pumpAndSettle();
    expect(find.text(r'$[0].name'), findsOneWidget);
    expect(
      tester.getSemantics(line('"id": 0')),
      matchesSemantics(
        label: r'$[0].id: "id": 0,',
        isButton: true,
        hasSelectedState: true,
        hasTapAction: true,
        hasLongPressAction: true,
      ),
    );
    // Tapping another replaces the selection, and holding adds to it.
    tester.semantics.longPress(
      find.semantics.byLabel(RegExp(r'^\$\[0\]\.id: ')),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 lines selected'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('copying the request confirms in the page', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Copy request').hitTestable());
    await tap(tester, find.text('Copy URL'));
    expect(copied.single, 'https://example.test/items?page=1');
    expect(find.text('Copied URL').hitTestable(), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a response can arrive while its request is open', (
    tester,
  ) async {
    await open(tester, items: null);
    expect(find.text('Waiting for response…'), findsOneWidget);
    complete(session.records.single.id);
    await tester.pumpAndSettle();
    await tap(tester, line('"id": 0'));
    expect(find.text(r'$[0].id'), findsOneWidget);
  });

  group('decoding', () {
    Future<void> show(
      WidgetTester tester, {
      Map<String, List<String>> headers = const {},
      BodyPreview? body,
      Size size = const Size(390, 844),
    }) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final id = session.startRequest(
        RequestSnapshot(
          method: 'GET',
          uri: Uri.parse(
            'https://example.test/login?next=%2Fcart%3Fstep%3D2&X-Amz-Expires=900',
          ),
        ),
      )!;
      session.completeRequest(
        id,
        response: ResponseSnapshot(
          statusCode: 200,
          headers: headers,
          body: body,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: DevRigTheme.dark(),
          home: Scaffold(
            body: NetworkRequestDetails(
              record: session.records.single,
              redactionPolicy: const RedactionPolicy.none(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder row(String text) =>
        find.textContaining(text, findRichText: true).hitTestable();

    final cookie =
        'prefs=${Uri.encodeComponent('{"theme":"dark"}')}; Max-Age=3600';

    testWidgets('a header opens as rows, and so do the values in it', (
      tester,
    ) async {
      await show(
        tester,
        headers: {
          'set-cookie': [cookie],
        },
      );
      await tap(tester, find.text('Headers').hitTestable());
      await tap(tester, row('set-cookie'));
      await tap(tester, find.text('Decode'));
      expect(find.text('Cookies'), findsOne);
      expect(row('"name": "prefs"'), findsOne);
      await tap(tester, row('"Max-Age": 3600'));
      expect(find.text('3600 seconds is 1 h'), findsOne);
      await tap(tester, find.byTooltip('Clear selection').last);

      await tap(tester, row('"value": '));
      await tap(tester, find.text('Decode').last);
      expect(find.text('JSON'), findsOne);
      await tap(tester, row('"theme": "dark"'));
      await tap(tester, find.text('Copy value').last);
      expect(copied, ['dark']);

      await tap(tester, find.byTooltip('Close').last);
      expect(find.text('JSON'), findsNothing);
      expect(find.text('Cookies'), findsOne);
      await tap(tester, find.byTooltip('Close'));
      expect(find.text('Cookies'), findsNothing);
      // What was selected is still selected.
      expect(find.byTooltip('Clear selection'), findsOne);
    });

    testWidgets('readings show in the bar, and rows are underlined', (
      tester,
    ) async {
      await show(
        tester,
        headers: {
          'cache-control': ['max-age=300'],
          'server': ['nginx'],
        },
      );
      await tap(tester, find.text('Headers').hitTestable());
      bool isUnderlined(String text) {
        var result = false;
        tester.widget<RichText>(row(text)).text.visitChildren((span) {
          result |= span.style?.decoration == TextDecoration.underline;
          return true;
        });
        return result;
      }

      expect(isUnderlined('cache-control'), isTrue);
      expect(isUnderlined('server'), isFalse);
      await tap(tester, row('cache-control'));
      expect(find.text('max-age is 5 min'), findsOne);
      expect(find.text('Decode'), findsNothing);
    });

    testWidgets('query parameters and the URL decode', (tester) async {
      await show(tester);
      await tap(tester, find.text('Request'));
      await tap(tester, find.text('Query parameters').hitTestable());
      await tap(tester, row('X-Amz-Expires: '));
      expect(find.text('900 seconds is 15 min'), findsOne);
      await tap(tester, find.text('Overview'));
      await tap(tester, row('https://example.test/login').last);
      await tap(tester, find.text('Decode').hitTestable());
      expect(row('"next": "/cart?step=2"'), findsOne);
    });

    testWidgets('a text body that is one token decodes', (tester) async {
      String part(Object json) =>
          base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
      await show(
        tester,
        body: BodyPreview(
          kind: BodyKind.text,
          text: '${part({'alg': 'none'})}.${part({'sub': 'ada'})}.\n',
        ),
      );
      expect(find.text('Copy text'), findsOne);
      await tap(tester, find.text('Decode JWT'));
      expect(row('"sub": "ada"'), findsOne);
    });

    testWidgets('search in a sheet stays above the keyboard', (tester) async {
      await show(
        tester,
        headers: {
          'set-cookie': [cookie],
        },
      );
      await tap(tester, find.text('Headers').hitTestable());
      await tap(tester, row('set-cookie'));
      await tap(tester, find.text('Decode'));
      await tap(tester, find.text('Find').hitTestable());
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(844 - 336),
      );
    });

    testWidgets('dragging opens the sheet fully, or closes it', (tester) async {
      await show(
        tester,
        headers: {
          'set-cookie': [for (var i = 0; i < 9; i++) 'c$i=$i; Path=/; Secure'],
        },
      );
      await tap(tester, find.text('Headers').hitTestable());
      await tap(tester, row('set-cookie'));
      await tap(tester, find.text('Decode'));
      final title = find.text('Cookies');
      final before = tester.getTopLeft(title).dy;
      expect(before, greaterThan(150));
      await tester.drag(row('"name": "c1"'), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title).dy, lessThan(100));
      await tester.fling(row('"name"').first, const Offset(0, 700), 4000);
      await tester.pumpAndSettle();
      expect(title, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('nothing paints over the round corners', (tester) async {
      await show(
        tester,
        headers: {
          'set-cookie': [cookie],
        },
      );
      await tap(tester, find.text('Headers').hitTestable());
      await tap(tester, row('set-cookie'));
      await tap(tester, find.text('Decode'));
      final sheet = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(sheet.shape, isA<RoundedRectangleBorder>());
      expect(sheet.clipBehavior, Clip.antiAlias);
    });

    testWidgets('large text fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await show(
        tester,
        size: const Size(320, 568),
        headers: {
          'set-cookie': [cookie],
        },
      );
      await tap(tester, find.text('Headers').hitTestable());
      await tap(tester, row('set-cookie'));
      await tap(tester, find.text('Decode'));
      expect(find.text('Cookies'), findsOne);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('wrapped JSON lines are as tall as their text', (tester) async {
    await open(tester, items: 3);
    // Some of these widths only just fit a line, or just don't.
    for (var width = 260.0; width < 330; width++) {
      tester.view.physicalSize = Size(width, 844);
      await tester.pumpAndSettle();
      final texts = find.descendant(
        of: find.byType(SliverJsonLines),
        matching: find.byType(RichText),
      );
      for (final text in tester.renderObjectList<RenderParagraph>(texts)) {
        expect(
          text.size.height,
          greaterThanOrEqualTo(text.getMaxIntrinsicHeight(text.size.width)),
          reason: '${text.text.toPlainText()} at $width',
        );
      }
    }
  });

  for (final size in [const Size(320, 568), const Size(844, 390)]) {
    testWidgets('large text fits ${size.width}×${size.height}', (tester) async {
      // The list needs more room than this, so open the details directly.
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      complete(start());
      await tester.pumpWidget(
        MaterialApp(
          theme: DevRigTheme.dark(),
          home: Scaffold(
            body: NetworkRequestDetails(
              record: session.records.single,
              onBack: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(200, 300), const Offset(0, -250));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Find'));
      expect(tester.takeException(), isNull);
      await tap(tester, find.byTooltip('Close search'));
      await tap(tester, line('"').first);
      expect(find.text('Copy line'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

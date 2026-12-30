import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_dev_rig/src/app/dev_rig_host.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _rig({
  List<DevRigTool> Function()? tools,
  List<GlobalTrigger> Function()? triggers,
  Widget home = const Scaffold(body: Text('home')),
  GlobalKey<NavigatorState>? navigator,
}) => DevRigHost(
  tools: tools ?? () => [],
  triggers: triggers ?? DevRig.defaultTriggers,
  child: MaterialApp(navigatorKey: navigator, home: home),
);

bool get _isOpen => DevRigHost.current!.isOpen;

Future<void> _tap(WidgetTester tester, Offset at, int ms) async {
  final gesture = await tester.createGesture();
  await gesture.down(at, timeStamp: Duration(milliseconds: ms));
  await gesture.up(timeStamp: Duration(milliseconds: ms + 40));
  await tester.pump();
}

Future<void> _backGesture(WidgetTester tester) async {
  Future<void> send(String method, [Object? arguments]) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/backgesture',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, arguments),
        ),
        (_) {},
      );
  Map<String, Object?> event(double progress) => {
    'touchOffset': [5.0, 300.0],
    'progress': progress,
    'swipeEdge': 0,
  };
  await send('startBackGesture', event(0));
  await tester.pump();
  await send('updateBackGestureProgress', event(.6));
  await tester.pump();
  await send('commitBackGesture');
  await tester.pumpAndSettle();
}

class _CustomTrigger extends GlobalTrigger {
  void Function()? open;
  @override
  void start(void Function() open) => this.open = open;
  @override
  void stop() => open = null;
}

void main() {
  const spot = Offset(200, 300);

  group('RapidTaps', () {
    testWidgets('opens on five fast taps in one spot', (tester) async {
      await tester.pumpWidget(_rig());
      for (var i = 0; i < 4; i++) {
        await _tap(tester, spot + Offset(i * 5, 0), i * 200);
      }
      expect(_isOpen, isFalse);
      await _tap(tester, spot, 800);
      expect(_isOpen, isTrue);
    });

    testWidgets('ignores slow and spread out taps', (tester) async {
      await tester.pumpWidget(_rig());
      for (var i = 0; i < 8; i++) {
        await _tap(tester, spot, i * 500);
      }
      expect(_isOpen, isFalse);
      for (var i = 0; i < 8; i++) {
        await _tap(tester, Offset(50 + i * 60, 300), 10000 + i * 100);
      }
      expect(_isOpen, isFalse);
    });

    testWidgets('can be limited to an area', (tester) async {
      await tester.pumpWidget(
        _rig(
          triggers: () => [
            RapidTaps(count: 3, area: const Rect.fromLTWH(0, 0, 80, 80)),
          ],
        ),
      );
      for (var i = 0; i < 3; i++) {
        await _tap(tester, spot, i * 100);
      }
      expect(_isOpen, isFalse);
      for (var i = 0; i < 3; i++) {
        await _tap(tester, const Offset(20, 20), 1000 + i * 100);
      }
      expect(_isOpen, isTrue);
    });
  });

  group('TwoFingerLongPress', () {
    testWidgets('opens, and the app sees no long press or tap', (tester) async {
      var reactions = 0;
      await tester.pumpWidget(
        _rig(
          home: GestureDetector(
            onTap: () => reactions++,
            onLongPress: () => reactions++,
            child: const ColoredBox(color: Colors.white),
          ),
        ),
      );
      final a = await tester.startGesture(spot);
      final b = await tester.startGesture(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 440));
      expect(_isOpen, isFalse);
      await tester.pump(const Duration(milliseconds: 20));
      expect(_isOpen, isTrue);
      await tester.pump(const Duration(seconds: 1));
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      expect(reactions, 0);
    });

    testWidgets('ignores one, three and moving fingers', (tester) async {
      await tester.pumpWidget(_rig());
      Future<void> hold(int fingers, {Offset move = Offset.zero}) async {
        final gestures = [
          for (var i = 0; i < fingers; i++)
            await tester.startGesture(Offset(100 + i * 100, 300)),
        ];
        if (move != Offset.zero) await gestures.first.moveBy(move);
        await tester.pump(const Duration(seconds: 1));
        for (final gesture in gestures) {
          await gesture.up();
        }
        await tester.pump();
        expect(_isOpen, isFalse);
      }

      await hold(1);
      await hold(3);
      await hold(2, move: const Offset(40, 0));
    });
  });

  testWidgets('starts, uses and stops a custom trigger', (tester) async {
    final trigger = _CustomTrigger();
    await tester.pumpWidget(_rig(triggers: () => [trigger]));
    trigger.open!();
    trigger.open!();
    await tester.pumpAndSettle();
    expect(find.text('No tools added.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(trigger.open, isNull);
    expect(DevRigHost.current, isNull);
  });

  testWidgets('tools run a callback or open a page; app state survives', (
    tester,
  ) async {
    var ran = 0;
    await tester.pumpWidget(
      _rig(
        home: const Scaffold(body: TextField()),
        tools: () => [
          DevRigTool(
            title: 'Run',
            icon: Icons.bolt,
            onTap: (context) {
              ran++;
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Done')));
            },
          ),
          DevRigTool.page(
            title: 'Page',
            icon: Icons.pages,
            builder: (_) => Scaffold(
              appBar: AppBar(),
              body: const TextField(
                decoration: InputDecoration(hintText: 'inside'),
              ),
            ),
          ),
        ],
      ),
    );
    await tester.enterText(find.byType(TextField), 'kept');
    DevRigHost.current!.open();
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus?.context?.widget,
      isNot(isA<EditableText>()),
    );
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(ran, 1);
    expect(find.text('Done'), findsOneWidget);
    await tester.tap(find.text('Page'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'inside'),
      'typing works',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close Dev Rig'));
    await tester.pumpAndSettle();
    expect(_isOpen, isFalse);
    expect(find.text('kept'), findsOneWidget);
  });

  testWidgets('back leaves the page, then Dev Rig, never the app', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      _rig(
        navigator: navigator,
        tools: () => [
          DevRigTool.page(
            title: 'Page',
            icon: Icons.pages,
            builder: (_) => const Scaffold(body: Text('tool page')),
          ),
        ],
      ),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('second')),
      ),
    );
    await tester.pumpAndSettle();

    for (final back in [
      () async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      },
      if (defaultTargetPlatform == TargetPlatform.android)
        () => _backGesture(tester),
    ]) {
      DevRigHost.current!.open();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Page'));
      await tester.pumpAndSettle();
      await back();
      expect(find.text('tool page'), findsNothing);
      expect(_isOpen, isTrue);
      await back();
      expect(_isOpen, isFalse);
      expect(find.text('second'), findsOneWidget, reason: 'app page kept');
    }
    // The app gets back again once Dev Rig is closed.
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _backGesture(tester);
    } else {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(find.text('second'), findsNothing);
  }, variant: TargetPlatformVariant.mobile());

  group('the sheet', () {
    late int appTaps;
    final page = find.text('tool page');
    // The handle is at the top of the sheet, below the app.
    const handle = Offset(400, 18);

    Future<void> open(WidgetTester tester) async {
      DevRigHost.current!.open();
      await tester.pumpAndSettle();
    }

    Future<void> show(WidgetTester tester) async {
      appTaps = 0;
      await tester.pumpWidget(
        _rig(
          home: GestureDetector(
            onTap: () => appTaps++,
            child: const ColoredBox(color: Colors.white),
          ),
          tools: () => [
            DevRigTool.page(
              title: 'Page',
              icon: Icons.pages,
              builder: (context) => Scaffold(
                body: ListView(
                  children: [
                    TextButton(
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => const SizedBox.expand(),
                      ),
                      child: const Text('tool page'),
                    ),
                    const SizedBox(height: 3000),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
      await open(tester);
    }

    testWidgets('follows the finger, and closes after a long drag', (
      tester,
    ) async {
      await show(tester);
      final before = tester.getTopLeft(find.text('Page'));
      final finger = await tester.startGesture(handle);
      await finger.moveBy(const Offset(0, 30));
      await finger.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(
        tester.getTopLeft(find.text('Page')).dy - before.dy,
        moreOrLessEquals(130, epsilon: 21),
      );
      expect(_isOpen, isTrue);
      await finger.moveBy(const Offset(0, 150));
      // Resting first, so this isn't a fling.
      await tester.pump(const Duration(seconds: 1));
      await finger.up();
      expect(_isOpen, isFalse);
      // The app reacts while the sheet still moves away.
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Page'), findsOneWidget);
      await tester.tapAt(const Offset(400, 500));
      expect(appTaps, 1);
      await tester.pumpAndSettle();
      expect(find.text('Page'), findsNothing);
      await open(tester);
      expect(find.text('Page').hitTestable(), findsOneWidget);
    });

    testWidgets('comes back after a short drag', (tester) async {
      await show(tester);
      final before = tester.getTopLeft(find.text('Page'));
      await tester.timedDragFrom(
        handle,
        const Offset(0, 100),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      expect(_isOpen, isTrue);
      expect(tester.getTopLeft(find.text('Page')), before);
    });

    testWidgets('closes with a flick from the title of any page', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.text('Page'));
      await tester.pumpAndSettle();
      // Further down the page scrolls.
      await tester.flingFrom(const Offset(400, 300), const Offset(0, 80), 1000);
      await tester.pumpAndSettle();
      expect(_isOpen, isTrue);
      await tester.fling(page, const Offset(0, 80), 1000);
      await tester.pumpAndSettle();
      expect(_isOpen, isFalse);
    });

    testWidgets('leaves drags to a sheet in front of it', (tester) async {
      await show(tester);
      await tester.tap(find.text('Page'));
      await tester.pumpAndSettle();
      // The title bar can be tapped too.
      await tester.tap(page);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.flingFrom(const Offset(400, 50), const Offset(0, 200), 1000);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(_isOpen, isTrue);
    });

    testWidgets('closes with a tap on the app above it', (tester) async {
      await show(tester);
      await tester.tapAt(const Offset(400, 4));
      await tester.pumpAndSettle();
      expect(_isOpen, isFalse);
      expect(appTaps, 0);
    });

    testWidgets('can be opened again while it closes', (tester) async {
      await show(tester);
      DevRigHost.current!.close();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await open(tester);
      expect(find.text('Page').hitTestable(), findsOneWidget);
    });
  });

  testWidgets('the list ends with the version of Dev Rig', (tester) async {
    await tester.pumpWidget(_rig());
    DevRigHost.current!.open();
    await tester.pumpAndSettle();
    expect(find.text('Dev Rig $devRigVersion'), findsOneWidget);
  });

  testWidgets('does not change the app title or browser URL', (tester) async {
    final calls = <String>[];
    void record(MethodChannel channel) => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return null;
        });
    await tester.pumpWidget(_rig());
    record(SystemChannels.platform);
    record(SystemChannels.navigation);
    DevRigHost.current!.open();
    await tester.pumpAndSettle();
    expect(
      calls,
      isNot(contains('SystemChrome.setApplicationSwitcherDescription')),
    );
    expect(calls, isNot(contains('routeInformationUpdated')));
  });

  testWidgets('the tools page fits a small phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      _rig(
        tools: () => [
          NetworkTool(),
          DevRigTool(
            title: 'A rather long tool name',
            icon: Icons.bolt,
            onTap: (_) {},
          ),
        ],
      ),
    );
    DevRigHost.current!.open();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

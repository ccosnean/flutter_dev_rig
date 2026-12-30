import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_dev_rig/src/network/explorer/json_edit_card.dart';
import 'package:flutter_dev_rig/src/network/mocks/mock_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late NetworkSession session;
  setUp(
    () => session = NetworkSession(
      captureEnabled: true,
      redactionPolicy: const RedactionPolicy.none(),
    ),
  );
  tearDown(() => session.close());

  String add({
    String path = '/users/1',
    bool mocked = false,
    Object? body = const {'name': 'Ada'},
  }) {
    final id = session.startRequest(
      RequestSnapshot(
        method: 'GET',
        uri: Uri.parse('https://example.test$path?page=2'),
      ),
      origin: mocked ? OutcomeOrigin.mock : OutcomeOrigin.network,
    )!;
    session.completeRequest(
      id,
      response: ResponseSnapshot(
        statusCode: 200,
        headers: {
          'content-type': ['application/json'],
        },
        body: BodyPreview(kind: BodyKind.json, text: jsonEncode(body)),
      ),
    );
    return id;
  }

  Future<void> show(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    List<EndpointRule> rules = const [],
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        theme: DevRigTheme.dark(),
        home: NetworkInspectorScreen(session: session, endpointRules: rules),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Moves a line of the body to where the bar doesn't cover it.
  Future<void> scrollTo(
    WidgetTester tester,
    Finder target, {
    double by = 100,
  }) async {
    await tester.scrollUntilVisible(
      target,
      by,
      scrollable: find
          .descendant(
            of: find.byType(MockEditor),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(tester.element(target.first), alignment: .3);
    await tester.pumpAndSettle();
  }

  Finder field(String key) => find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(EditableText),
  );
  Finder line(String text) =>
      find.textContaining(text, findRichText: true).hitTestable();
  String textOf(WidgetTester tester, String key) =>
      tester.widget<EditableText>(field(key)).controller.text;

  testWidgets('a request becomes a mock for the next one', (tester) async {
    final id = add();
    await show(tester);
    expect(find.byTooltip('Mocks'), findsNothing);
    await tap(tester, find.byKey(ValueKey(id)));
    await tap(tester, find.byTooltip('Mock the response'));
    expect(textOf(tester, 'status'), '200');
    await tap(tester, find.text('Headers'));
    expect(line('content-type: application/json'), findsOneWidget);
    await tap(tester, find.text('500'));
    await tap(tester, find.byKey(const ValueKey('edit body')));
    expect(textOf(tester, 'text'), '{\n  "name": "Ada"\n}');
    await tester.enterText(field('text'), '{"error":"down"}');
    await tap(tester, find.text('Apply'));
    expect(line('down'), findsOneWidget);
    await tap(tester, find.text('Save'));
    expect(
      find.text('The next GET /users/1 gets this response.'),
      findsOneWidget,
    );
    final mock = session.mocks.all.single;
    expect(mock.key, 'GET https://example.test/users/1');
    expect((mock.statusCode, mock.body), (500, '{"error":"down"}'));
    expect((mock.once, mock.enabled), (true, true));
  });

  testWidgets('mocks are listed, switched, changed and deleted', (
    tester,
  ) async {
    session.mocks.save(ResponseMock.from(sessionRecord(session, add())));
    await show(tester);
    await tap(tester, find.byTooltip('Mocks'));
    expect(find.text('200 · Every request · example.test'), findsOneWidget);
    expect(find.text('Kept until the app restarts.'), findsOneWidget);
    await tap(tester, find.byType(Switch));
    expect(session.mocks.enabledCount, 0);

    await tap(tester, find.text('GET /users/1'));
    await tester.enterText(field('status'), '404');
    await tester.pump();
    await tap(tester, find.text('Save'));
    expect(session.mocks.all.single.statusCode, 404);
    // Saving is meant to be used.
    expect(session.mocks.enabledCount, 1);

    await tap(tester, find.text('GET /users/1'));
    await tap(tester, find.byTooltip('Delete mock'));
    expect(session.mocks.all, isEmpty);
    expect(find.textContaining('No mocks.'), findsOneWidget);
  });

  testWidgets('opening a request again continues with its mock', (
    tester,
  ) async {
    final id = add();
    session.mocks.save(
      ResponseMock(
        method: 'GET',
        origin: 'https://example.test',
        path: '/users/1',
        statusCode: 503,
        body: 'mine',
      ),
    );
    await show(tester);
    await tap(tester, find.byKey(ValueKey(id)));
    await tap(tester, find.byTooltip('Mock the response'));
    expect(find.text('mine'), findsOneWidget);
    await tap(tester, find.text('Use captured'));
    expect(textOf(tester, 'status'), '200');
    expect(line('Ada'), findsOneWidget);
  });

  testWidgets('parts of a body are edited and removed on their own', (
    tester,
  ) async {
    final id = add(
      body: {
        'user': {'name': 'Ada', 'age': 36},
        'tags': ['a', 'b'],
        'long': [for (var i = 0; i < 2000; i++) 'item-$i'],
      },
    );
    await show(tester);
    await tap(tester, find.byKey(ValueKey(id)));
    await tap(tester, find.byTooltip('Mock the response'));
    // Too long to type in.
    expect(find.text('Replace all'), findsOneWidget);

    await scrollTo(tester, find.textContaining('"name"', findRichText: true));
    await tap(tester, line('"name"'));
    await tap(tester, find.text('Edit'));
    // It's a text, so there are no quotes to take care of.
    final edited = find.descendant(
      of: find.byType(JsonEditCard),
      matching: find.byType(EditableText),
    );
    final value = tester.widget<EditableText>(edited).controller;
    expect(value.text, 'Ada');
    expect((value.selection.start, value.selection.end), (0, 3));
    expect(tester.widget<EditableText>(edited).focusNode.hasFocus, isTrue);
    // The rest stays in view, but can't be tapped.
    expect(find.textContaining('"age"', findRichText: true), findsOneWidget);
    expect(line('"age"'), findsNothing);
    await tester.enterText(edited, 'Grace');
    await tap(tester, find.text('Cancel'));
    expect(line('Ada'), findsOneWidget);
    await tap(tester, find.text('Edit'));
    await tester.enterText(edited, 'Grace');
    await tester.pump();
    await tap(tester, find.text('Apply'));
    expect(find.byType(JsonEditCard), findsNothing);
    expect(line('Grace'), findsOneWidget);

    await scrollTo(tester, find.textContaining('"a"', findRichText: true));
    await tap(tester, line('"a"'));
    await tap(tester, find.text('More'));
    await tap(tester, find.text('Remove'));

    await tap(tester, find.text('Save'));
    final body = jsonDecode(session.mocks.all.single.body) as Map;
    expect(body['user'], {'name': 'Grace', 'age': 36});
    expect(body['tags'], ['b']);
    expect(body['long'], hasLength(2000));
  });

  testWidgets('lines are held, edited together and saved in one go', (
    tester,
  ) async {
    final id = add(
      body: {
        'name': 'Ada',
        'age': 36,
        'tags': ['a', 'b'],
      },
    );
    await show(tester);
    await tap(tester, find.byKey(ValueKey(id)));
    await tap(tester, find.byTooltip('Mock the response'));
    await scrollTo(tester, find.textContaining('"name"', findRichText: true));
    await tester.longPress(line('"name"'));
    await tester.pumpAndSettle();
    await tap(tester, line('"age"'));
    await tap(tester, find.text('Edit 2 lines'));
    final edited = find.descendant(
      of: find.byType(JsonEditCard),
      matching: find.byType(EditableText),
    );
    await tester.enterText(edited, '"name": Ada');
    await tester.pump();
    expect(find.textContaining('Not valid JSON'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
          .onPressed,
      isNull,
    );
    await tester.enterText(edited, '"name": ');
    await tester.pump();
    await tap(tester, find.bySemanticsLabel(r'Insert ""'));
    expect(tester.widget<EditableText>(edited).controller.text, '"name": ""');
    // Save includes a change that wasn't applied.
    await tap(tester, find.text('Save'));
    expect(jsonDecode(session.mocks.all.single.body), {
      'name': '',
      'tags': ['a', 'b'],
    });
  });

  for (final inEditor in [true, false]) {
    testWidgets('the bar leaves cleanly after copying and deselecting, '
        '${inEditor ? 'in a mock' : 'in a request'}', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => null,
        );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final id = add();
      await show(tester);
      await tap(tester, find.byKey(ValueKey(id)));
      if (inEditor) await tap(tester, find.byTooltip('Mock the response'));
      // An error in a frame of the animation is an error here too.
      Future<void> settle() async {
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull);
        }
      }

      Future<void> select() async {
        await tester.tap(line('"name"'));
        await settle();
        expect(find.byTooltip('Clear selection'), findsOneWidget);
      }

      await select();
      await tester.tap(find.text('More'));
      await settle();
      await tester.tap(find.text('Copy key'));
      await settle();
      await tester.pump(const Duration(seconds: 2));
      await settle();
      expect(find.byTooltip('Clear selection'), findsNothing);
      // The same row again, and the button.
      await select();
      await tester.tap(line('"name"'));
      await settle();
      expect(find.byTooltip('Clear selection'), findsNothing);
      await select();
      await tester.tap(find.byTooltip('Clear selection'));
      await settle();
      expect(find.byTooltip('Clear selection'), findsNothing);
    });
  }

  testWidgets('a mock can ask for the same query and request body', (
    tester,
  ) async {
    final id = session.startRequest(
      RequestSnapshot(
        method: 'POST',
        uri: Uri.parse('https://example.test/search?page=2'),
        body: BodyPreview(kind: BodyKind.json, text: '{"q":"a"}'),
      ),
    )!;
    session.completeRequest(id, response: ResponseSnapshot(statusCode: 200));
    await show(tester);
    await tap(tester, find.byKey(ValueKey(id)));
    await tap(tester, find.byTooltip('Mock the response'));
    await tap(tester, find.text('page=2'));
    await tap(tester, find.text('Same as captured'));
    await tap(tester, find.text('Every request'));
    await tap(tester, find.text('Save'));
    expect(
      find.text('Every POST /search?page=2 gets this response.'),
      findsOneWidget,
    );
    final mock = session.mocks.all.single;
    expect((mock.query, mock.requestBody), ('page=2', '{"q":"a"}'));
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.byTooltip('Mocks'));
    expect(
      find.text('200 · Every request · example.test · Same request body'),
      findsOneWidget,
    );
  });

  testWidgets('a mock can cover all paths of an endpoint rule', (tester) async {
    final id = add();
    await show(
      tester,
      rules: [
        EndpointRule(pattern: RegExp('/users/[^/]+'), template: '/users/:id'),
      ],
    );
    Future<void> open() async {
      await tap(tester, find.byKey(ValueKey(id)));
      await tap(tester, find.byTooltip('Mock the response'));
    }

    await open();
    await tap(tester, find.text('Save'));
    expect(session.mocks.all.single.path, '/users/1');
    await tap(tester, find.byTooltip('Back'));

    await open();
    await tap(tester, find.text('/users/:id'));
    await tap(tester, find.text('Save'));
    final mock = session.mocks.all.single;
    expect(mock.path, '/users/:id');
    expect(
      mock.matches('GET', Uri.parse('https://example.test/users/9')),
      true,
    );
  });

  testWidgets('mistakes are explained before saving', (tester) async {
    final id = add();
    await show(tester);
    await tap(tester, find.byKey(ValueKey(id)));
    await tap(tester, find.byTooltip('Mock the response'));
    bool canSave() =>
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
            .onPressed !=
        null;
    await tap(tester, find.byKey(const ValueKey('edit body')));
    await tester.enterText(field('text'), '{"name":');
    await tap(tester, find.text('Apply'));
    expect(find.textContaining('Not valid JSON'), findsOneWidget);
    expect(canSave(), isTrue);
    await tester.enterText(field('status'), '99');
    await tester.pump();
    expect(canSave(), isFalse);
    await tester.enterText(field('status'), '200');
    await tester.pump();
    expect(canSave(), isTrue);
    await tap(tester, find.byKey(const ValueKey('edit headers')));
    await tester.enterText(field('text'), 'a: 1\nno colon');
    await tester.pump();
    expect(find.text('Line 2: write it as name: value'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Apply'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('headers are selected and edited like the body', (tester) async {
    session.mocks.save(
      ResponseMock(
        method: 'GET',
        origin: 'https://example.test',
        path: '/users/1',
        headers: {
          'x-b': ['2'],
          'set-cookie': ['a=1', 'b=2'],
        },
        body: '{}',
      ),
    );
    await show(tester);
    await tap(tester, find.byTooltip('Mocks'));
    await tap(tester, find.text('GET /users/1'));
    await tap(tester, find.text('Headers'));
    // Two values with the same name are rows of their own.
    await tap(tester, line('set-cookie: a=1'));
    await tap(tester, line('set-cookie: b=2'));
    expect(find.text('set-cookie'), findsOneWidget);
    await tap(tester, find.text('Edit'));
    expect(textOf(tester, 'header value'), 'b=2');
    expect(
      tester.widget<EditableText>(field('header value')).focusNode.hasFocus,
      isTrue,
    );
    await tester.enterText(field('header name'), 'not valid');
    await tester.pump();
    expect(find.text('Not a valid header name'), findsOneWidget);
    await tester.enterText(field('header name'), 'Set-Cookie');
    await tester.enterText(field('header value'), 'b=3');
    await tester.pump();
    await tap(tester, find.text('Raw'));
    expect(textOf(tester, 'header lines'), 'Set-Cookie: b=3');
    await tap(tester, find.text('Name and value'));
    await tap(tester, find.text('Apply'));
    expect(line('set-cookie: b=3'), findsOneWidget);

    // Several as text, in the place of the first.
    await tester.longPress(line('set-cookie: a=1'));
    await tester.pumpAndSettle();
    await tap(tester, line('x-b: 2'));
    await tap(tester, find.text('Edit 2 rows'));
    expect(textOf(tester, 'header lines'), 'set-cookie: a=1\nx-b: 2');
    await tester.enterText(field('header lines'), 'x-c: 4');
    await tester.pump();
    await tap(tester, find.text('Apply'));

    await tap(tester, find.text('Add header'));
    await tester.enterText(field('header name'), 'x-new');
    await tester.enterText(field('header value'), 'yes');
    await tester.pump();
    await tap(tester, find.text('Apply'));
    await tap(tester, line('x-c: 4'));
    await tap(tester, find.text('More'));
    await tap(tester, find.text('Remove'));

    // Save includes a change that wasn't applied.
    await tap(tester, line('x-new: yes'));
    await tap(tester, find.text('Edit'));
    await tester.enterText(field('header value'), 'no');
    await tester.pump();
    await tap(tester, find.text('Save'));
    expect(session.mocks.all.single.headers, {
      'set-cookie': ['b=3'],
      'x-new': ['no'],
    });
  });

  testWidgets('mocked requests are marked and can be searched', (tester) async {
    add();
    add(path: '/fake', mocked: true);
    await show(tester);
    expect(find.text('Mock 200'), findsOneWidget);
    expect(find.text('200'), findsOneWidget);
    final found = const TrafficQuery(search: 'mock').apply(session.records);
    expect(found.single.request.uri.path, '/fake');
  });

  testWidgets('the details pane of a wide window has the button too', (
    tester,
  ) async {
    final id = add();
    await show(tester, size: const Size(1280, 900));
    await tap(tester, find.byKey(ValueKey(id)));
    await tap(tester, find.byTooltip('Mock the response'));
    await tap(tester, find.text('Save'));
    expect(session.mocks.all, hasLength(1));
  });

  for (final size in const [Size(320, 568), Size(844, 390)]) {
    testWidgets('large text fits ${size.width}×${size.height}', (tester) async {
      final id = add();
      await show(tester, size: size, textScale: 2);
      await tap(tester, find.byKey(ValueKey(id)));
      await tap(tester, find.byTooltip('Mock the response'));
      for (final text in ['{', '"name"']) {
        await scrollTo(tester, find.textContaining(text, findRichText: true));
        // The start of the row folds it.
        final row = find.textContaining(text, findRichText: true).first;
        await tester.tapAt(Offset(200, tester.getCenter(row).dy));
        await tester.pumpAndSettle();
        await tap(tester, find.text('Edit'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tap(tester, find.text('Cancel'));
        await tap(tester, find.byTooltip('Clear selection'));
      }
      await scrollTo(tester, find.text('Headers'), by: -100);
      await tap(tester, find.text('Headers'));
      await tap(tester, find.text('Add header'));
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Cancel'));
      await tap(tester, find.text('Save'));
      await tap(tester, find.byTooltip('Back'));
      await tap(tester, find.byTooltip('Mocks'));
      expect(find.byType(Switch), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

CapturedOperation sessionRecord(NetworkSession session, String id) =>
    session.records.firstWhere((record) => record.id == id);

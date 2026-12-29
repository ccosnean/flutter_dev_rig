import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

String encode(Object value) =>
    base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
final token =
    '${encode({'alg': 'HS256'})}.${encode({'sub': 'demo-user', 'password': 'claim-secret', 'exp': 1893456000})}.c2ln';

void main() {
  testWidgets(
    'wrapped pretty JSON stays lazy and search scrolls to long values',
    (tester) async {
      final payload = List.generate(
        200,
        (index) => {'description': '${'long value ' * 25}item-$index'},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 390,
              child: JsonExplorer(text: jsonEncode(payload)),
            ),
          ),
        ),
      );
      expect(find.byType(RichText).evaluate().length, lessThan(100));
      await tester.tap(find.text('Find'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'item-199');
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(
        find
            .byWidgetPredicate(
              (widget) =>
                  widget is RichText &&
                  widget.text.toPlainText().startsWith('"description":') &&
                  widget.text.toPlainText().contains('item-199'),
            )
            .hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'JSON opens fully expanded with pretty syntax and deliberate collapse',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: JsonExplorer(
              text: '{"outer":{"items":[{"name":"Ada"},true]},"empty":[]}',
            ),
          ),
        ),
      );
      expect(
        find.textContaining('"name": "Ada"', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('"empty": []', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('},', findRichText: true), findsWidgets);
      // Selecting a line should not unexpectedly hide its descendants.
      await tester.tap(find.textContaining('"outer": {', findRichText: true));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('"name": "Ada"', findRichText: true),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Collapse outer'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('"name": "Ada"', findRichText: true),
        findsNothing,
      );
      await tester.tap(find.byTooltip('Clear selection'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Find'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ada');
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('"name": "Ada"', findRichText: true),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('JWT body action decodes and copies actual claims', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text']! as String;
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
      MaterialApp(
        home: Scaffold(
          body: JsonExplorer(
            text: jsonEncode({'accessToken': token}),
            redactionPolicy: const RedactionPolicy.none(),
          ),
        ),
      ),
    );
    await tester.tap(find.textContaining('accessToken', findRichText: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Decode JWT'));
    await tester.pumpAndSettle();
    expect(find.text('JWT'), findsOneWidget);
    expect(find.textContaining('claim-secret'), findsOneWidget);
    expect(find.textContaining('signature is not verified'), findsOneWidget);
    await tester.tap(find.textContaining('"claims": {', findRichText: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy object'));
    await tester.pumpAndSettle();
    expect(jsonDecode(copied!)['password'], 'claim-secret');
    expect(tester.takeException(), isNull);
  });

  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'full session policy reaches headers, details and cURL at $width px',
      (tester) async {
        tester.view.physicalSize = Size(width, 950);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final session = NetworkSession(
          captureEnabled: true,
          redactionPolicy: const RedactionPolicy.none(),
        );
        addTearDown(session.close);
        final id = session.startRequest(
          RequestSnapshot(
            method: 'POST',
            uri: Uri.parse('https://example.test/items?token=query-secret'),
            headers: {
              'authorization': ['Bearer $token'],
            },
            body: BodyPreview(
              kind: BodyKind.json,
              text: '{"password":"body-secret"}',
            ),
          ),
        )!;
        session.completeRequest(
          id,
          response: ResponseSnapshot(
            statusCode: 200,
            body: BodyPreview(
              kind: BodyKind.json,
              text: '{"secret":"response-secret"}',
            ),
          ),
        );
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
          MaterialApp(
            theme: DevRigTheme.dark(),
            home: NetworkInspectorScreen(session: session),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey(id)));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('response-secret', findRichText: true),
          findsOneWidget,
        );
        expect(find.textContaining('Sensitive content redacted'), findsNothing);
        await tester.tap(find.byTooltip('Copy request'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy cURL'));
        await tester.pumpAndSettle();
        expect(copied, contains(token));
        expect(copied, contains('body-secret'));
        expect(copied, contains('query-secret'));
        await tester.tap(find.text('Request'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Headers').hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(
          find.textContaining('authorization', findRichText: true),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Decode JWT'));
        await tester.pumpAndSettle();
        expect(find.text('JWT'), findsOneWidget);
        expect(find.textContaining('claim-secret'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

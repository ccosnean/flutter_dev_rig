import 'package:app_network_core/app_network_core.dart';
import 'package:app_network_flutter/app_network_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('summary reacts to records, capture state and session closure', (
    tester,
  ) async {
    final session = AppNetworkSession();
    addTearDown(session.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AppNetworkSessionSummary(session: session)),
      ),
    );
    expect(find.text('Recording: Paused'), findsOneWidget);
    expect(find.text('Records: 0'), findsOneWidget);
    session.resumeCapture();
    session.startRequest(
      RequestSnapshot(method: 'GET', uri: Uri.parse('https://example.test/')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Recording: Enabled'), findsOneWidget);
    expect(find.text('Records: 1'), findsOneWidget);
    session.clear();
    await tester.pumpAndSettle();
    expect(find.text('Records: 0'), findsOneWidget);
    session.close();
    await tester.pumpAndSettle();
    expect(find.text('Recording: Closed'), findsOneWidget);
  });

  testWidgets(
    'widget swaps session subscriptions without owning either store',
    (tester) async {
      final first = AppNetworkSession();
      final second = AppNetworkSession(captureEnabled: true);
      addTearDown(first.close);
      addTearDown(second.close);
      Widget summary(NetworkSessionView session) =>
          MaterialApp(home: AppNetworkSessionSummary(session: session));
      await tester.pumpWidget(summary(first));
      await tester.pumpWidget(summary(second));
      await tester.pumpAndSettle();
      expect(find.text('Recording: Enabled'), findsOneWidget);
      first.close();
      second.startRequest(
        RequestSnapshot(method: 'GET', uri: Uri.parse('https://example.test/')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Records: 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(second.isClosed, isFalse);
    },
  );
}

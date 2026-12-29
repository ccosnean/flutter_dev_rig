import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

/// tools/check.sh runs this file with DEV_RIG unset and set.
const _on = bool.fromEnvironment('DEV_RIG');

void main() {
  test('is on only with DEV_RIG=true', () => expect(devRigEnabled, _on));

  testWidgets('attaches, opens and runs tools only when enabled', (
    tester,
  ) async {
    final dio = Dio();
    DevRig.attachDio(dio);
    DevRig.attachDio(dio);
    expect(
      dio.interceptors.whereType<DevRigDioInterceptor>(),
      hasLength(_on ? 1 : 0),
    );

    var built = 0;
    await tester.pumpWidget(
      DevRig(
        tools: () {
          built++;
          return [NetworkTool()];
        },
        child: const MaterialApp(home: Text('app')),
      ),
    );
    DevRig.open();
    await tester.pumpAndSettle();
    expect(find.text('Network'), _on ? findsOneWidget : findsNothing);
    expect(built, _on ? greaterThan(0) : 0);
    expect(find.text('app'), findsOneWidget);
    if (!_on) return;

    await tester.tap(find.text('Network'));
    await tester.pumpAndSettle();
    expect(find.byType(NetworkInspectorScreen), findsOneWidget);
    DevRig.close();
    await tester.pumpAndSettle();
    expect(find.byType(NetworkInspectorScreen), findsNothing);
    expect(
      () => DevRig.useSession(NetworkSession.new),
      throwsStateError,
      reason: 'the session already exists',
    );
  });
}

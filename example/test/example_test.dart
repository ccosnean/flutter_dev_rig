import 'package:dev_rig_showcase/main.dart' as example;
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('five taps open the tools when Dev Rig is on', (tester) async {
    example.main();
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.tapAt(const Offset(60, 500));
    }
    await tester.pumpAndSettle();
    expect(find.text('Say hello'), devRigEnabled ? findsOne : findsNothing);
    if (!devRigEnabled) return;
    await tester.tap(find.text('Say hello'));
    await tester.pumpAndSettle();
    expect(find.text('Hello from a tool'), findsOne);
    await tester.tap(find.text('Build info'));
    await tester.pumpAndSettle();
    expect(find.text('Put anything here'), findsOne);
  });
}

import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'is on by default outside release builds',
    () => expect(devRigEnabled, isTrue),
    skip: const bool.hasEnvironment('DEV_RIG')
        ? 'DEV_RIG was set for this run'
        : false,
  );

  test(
    'follows DEV_RIG when it is set',
    () => expect(devRigEnabled, const bool.fromEnvironment('DEV_RIG')),
    skip: const bool.hasEnvironment('DEV_RIG')
        ? false
        : 'run with --dart-define=DEV_RIG=true or false',
  );
}

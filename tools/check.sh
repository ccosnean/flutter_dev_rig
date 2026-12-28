#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

flutter pub get
dart format --output=none --set-exit-if-changed packages example tools
dart analyze --fatal-infos tools
dart run tools/check_boundaries.dart
for package in dev_rig_core dio_dev_rig; do
  (cd "packages/$package" && dart analyze --fatal-infos && dart test)
done
for package in flutter_dev_rig network_dev_rig; do
  (cd "packages/$package" && flutter analyze --no-pub && flutter test --no-pub)
done
(cd example/showcase && flutter analyze --no-pub && flutter test --no-pub && flutter build web --no-pub)

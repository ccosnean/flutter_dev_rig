#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

flutter pub get
dart format --output=none --set-exit-if-changed packages example tools
dart analyze --fatal-infos tools
dart run tools/check_boundaries.dart
(cd packages/app_network_core && dart analyze --fatal-infos && dart test)
(cd packages/app_network_dio && dart analyze --fatal-infos && dart test)
(cd packages/app_network_flutter && flutter analyze --no-pub && flutter test --no-pub)
(cd example/showcase && flutter analyze --no-pub && flutter test --no-pub && flutter build web --no-pub)

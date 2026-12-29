#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

flutter pub get
(cd example && flutter pub get)
dart format --output=none --set-exit-if-changed lib test example tools
dart run tools/check_boundaries.dart
flutter analyze --no-pub
flutter test --no-pub
flutter test --no-pub --dart-define=DEV_RIG=true test/app test/build_info
(cd example && flutter analyze --no-pub && flutter test --no-pub &&
  flutter test --no-pub --dart-define=DEV_RIG=true test/example_test.dart)
bash tools/check_tree_shaking.sh

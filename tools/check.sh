#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

flutter pub get
(cd example && flutter pub get)
dart format --output=none --set-exit-if-changed lib test example tools
dart run tools/check_boundaries.dart
flutter analyze --no-pub
flutter test --no-pub
(cd example && flutter analyze --no-pub && flutter test --no-pub && flutter build web --no-pub)

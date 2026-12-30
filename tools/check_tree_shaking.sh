#!/usr/bin/env bash
# Builds the example for release with DEV_RIG unset and set, and checks that
# Dev Rig and what the example passes to it are in the output only when it's set.
set -euo pipefail
cd "$(dirname "$0")/../example"

markers=('Decode JWT' 'REDACTED' 'Close Dev Rig' 'Signing certificate'
  'Git commit' 'shop.example' 'Mock the response')
flutter build web --no-pub -o build/rig_off
flutter build web --no-pub --dart-define=DEV_RIG=true -o build/rig_on
for marker in "${markers[@]}"; do
  if grep -q "$marker" build/rig_off/main.dart.js; then
    echo "'$marker' is in a build without DEV_RIG." >&2
    exit 1
  fi
  if ! grep -q "$marker" build/rig_on/main.dart.js; then
    echo "'$marker' is missing with DEV_RIG=true, so this check proves nothing." >&2
    exit 1
  fi
done
echo "Nothing from Dev Rig is left in a build without DEV_RIG."

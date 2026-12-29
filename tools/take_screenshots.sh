#!/usr/bin/env bash
# Takes the pictures in screenshots/ from the example app on an iOS simulator:
#   bash tools/take_screenshots.sh ["iPhone 17 Pro"]
# Needs macOS with Xcode and ImageMagick. It uses a copy of the example and a new
# simulator, so neither runners nor personal settings end up in the repository.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
out=${OUT:-$root/screenshots}
commit=$(git rev-parse --short HEAD)
work=$(mktemp -d)
device=$(xcrun simctl create 'Dev Rig pictures' "${1:-iPhone 17 Pro}")
run=

cleanup() {
  if [[ -n $run ]]; then kill "$run" 2>/dev/null || true; fi
  xcrun simctl shutdown "$device" 2>/dev/null || true
  xcrun simctl delete "$device"
  rm -rf "$work"
}
trap cleanup EXIT

git ls-files -co --exclude-standard -- lib example pubspec.yaml analysis_options.yaml |
  grep -vE '^example/(ios|android)/' |
  while read -r file; do if [[ -f $file ]]; then echo "$file"; fi; done |
  rsync -a --files-from=- . "$work/"

(
  xcrun simctl boot "$device"
  xcrun simctl bootstatus "$device" >/dev/null
  xcrun simctl spawn "$device" defaults write -g AppleLanguages -array en-US
  xcrun simctl spawn "$device" defaults write -g AppleLocale en_US
  xcrun simctl ui "$device" appearance dark
) &
booting=$!
cd "$work/example"
flutter create --platforms=ios --project-name dev_rig_showcase . >/dev/null
flutter build ios --simulator --debug -t tool/device_screenshots.dart \
  --dart-define=DEV_RIG=true --dart-define=GIT_COMMIT="$commit" \
  --dart-define=PICTURES="$work/pictures" >"$work/build.log" 2>&1 ||
  { tail -40 "$work/build.log" >&2; exit 1; }
wait "$booting"

flutter run -d "$device" --use-application-binary=build/ios/iphonesimulator/Runner.app \
  </dev/null >"$work/run.log" 2>&1 &
run=$!
mkdir -p "$out" "$work/pictures"
taken=0
for _ in $(seq 600); do
  while read -r name; do
    xcrun simctl status_bar "$device" override --time "$(date +%H:%M)" \
      --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4
    xcrun simctl io "$device" screenshot "$work/$name.png" >/dev/null 2>&1
    # Half size is sharp in a README and a fraction of the bytes.
    magick "$work/$name.png" -resize 50% -strip "$out/$name.png"
    # The app goes on once this exists.
    mv "$work/$name.png" "$work/pictures/"
    echo "Took $name"
    taken=$((taken + 1))
  done < <(grep -ao 'PICTURE [a-z-]*' "$work/run.log" | tail -n +$((taken + 1)) | cut -d' ' -f2)
  if grep -aqE 'PICTURES (DONE|FAILED)' "$work/run.log"; then break; fi
  if ! kill -0 "$run" 2>/dev/null; then break; fi
  sleep .3
done
if ! grep -aq 'PICTURES DONE' "$work/run.log"; then
  tail -40 "$work/run.log" >&2
  exit 1
fi

bash "$root/tools/compose_overview.sh" "$out"

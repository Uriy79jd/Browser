#!/bin/bash
# Builds for the simulator, photographs each staged screen, then runs the tests.
set -eo pipefail
xcodebuild -project Glint.xcodeproj -scheme Glint -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build-sim ARCHS=arm64 build-for-testing 2>&1 | grep -E "error:|BUILD"
ID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if x['name'].startswith('iPhone') and 'Pro' in x['name'] and 'Max' not in x['name']][-1])")
xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" -b >/dev/null
xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100
xcrun simctl spawn "$ID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl install "$ID" build-sim/Build/Products/Debug-iphonesimulator/Glint.app
mkdir -p shots
launch() { xcrun simctl terminate "$ID" com.camren.glint 2>/dev/null || true; xcrun simctl launch "$ID" com.camren.glint "$@" -AppleLanguages "(en)" -AppleLocale en_US >/dev/null; }
snap() { xcrun simctl io "$ID" screenshot "shots/$1.png" >/dev/null 2>&1; }
shot() { local n=$1 w=$2; shift 2; launch "$@"; sleep "$w"; snap "$n"; }
ONLY="${ONLY:-all}"
film() { # name, wait before, seconds, args...
  local n=$1 w=$2 l=$3; shift 3
  launch "$@"; sleep "$w"
  xcrun simctl io "$ID" recordVideo --codec h264 --force "shots/$n.mp4" >/dev/null 2>&1 & local P=$!
  sleep "$l"; kill -INT $P; wait $P 2>/dev/null || true
}
shot 0-warm 20 -demo home
for p in ${GLASSES:-prism seaglass cathedral honey opal cobalt uranium obsidian}; do shot "1-home-$p" 8 -demo home -glass $p; done
shot 2-page 16 -demo page
shot 2-page-dark 14 -demo page -glass cobalt -page https://news.ycombinator.com
shot 3-search 9 -demo search -words "sea gla"
shot 3-search-sum 8 -demo search -words "18% * 240" -glass honey
shot 4-menu 17 -demo menu
shot 4-site 12 -demo site
shot 6-tabs 38 -demo desk
film 2-open 1 13 -demo page -page https://example.com
film 2-molten 1 12 -demo page -page https://example.com -opening molten -glass honey
film 2-breath 1 12 -demo page -page https://example.com -opening breath -glass opal
film 5-focus 9 11 -demo fold
shot 6-shatter-a 38 -demo crumple -hold 0.30
shot 6-shatter-b 38 -demo crumple -hold 0.55
film 7-clear 7 12 -demo clear
shot 8-history 8 -demo library
shot 8-reader 8 -demo reader -glass cathedral
shot 8-onepager 8 -demo onepager
shot 8-settings 8 -demo settings -glass seaglass
shot 8-glass 10 -demo glass
shot 9-private 8 -demo private
xcrun simctl terminate "$ID" com.camren.glint || true
xcrun simctl spawn "$ID" log show --last 9m --predicate 'process == "Glint" AND messageType >= 16' --style compact 2>/dev/null | grep -iE "Lamp:|STALL|fatal|crash|exception|shader" | head -60 > shots/log.txt || true
rm -rf /tmp/glint-shots; mkdir -p /tmp/glint-shots
xcodebuild -project Glint.xcodeproj -scheme Glint -destination "id=$ID" -derivedDataPath build-sim ARCHS=arm64 test-without-building 2>&1 \
  | grep -E "error:|passed|failed|Executed|LIST|PAGER|Crash" | tee shots/tests.txt || true
cp /tmp/glint-shots/*.png shots/ || true
ls -la shots | tail -40
cd shots; for f in *.png; do sips -Z 1100 "$f" >/dev/null 2>&1 || true; done

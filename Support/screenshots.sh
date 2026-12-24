#!/bin/bash
# Builds for the simulator, photographs each staged screen, then runs the tests.
set -eo pipefail
xcodebuild -project Deckle.xcodeproj -scheme Deckle -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build-sim ARCHS=arm64 build-for-testing 2>&1 | grep -E "error:|BUILD"
ID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if x['name'].startswith('iPhone') and 'Pro' in x['name'] and 'Max' not in x['name']][-1])")
xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" -b >/dev/null
xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100
xcrun simctl spawn "$ID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl install "$ID" build-sim/Build/Products/Debug-iphonesimulator/Deckle.app
mkdir -p shots
launch() { xcrun simctl terminate "$ID" com.camren.deckle 2>/dev/null || true; xcrun simctl launch "$ID" com.camren.deckle "$@" -AppleLanguages "(en)" -AppleLocale en_US >/dev/null; }
snap() { xcrun simctl io "$ID" screenshot "shots/$1.png" >/dev/null 2>&1; }
want() { [ -z "$ONLY" ] || [[ "$1" =~ $ONLY ]]; }
# If the app has stopped answering, this says where.
where() { local P=$(pgrep -x Deckle | tail -1); [ -n "$P" ] && sample "$P" 2 -file "shots/sample-$1.txt" >/dev/null 2>&1 || true; }
shot() { want "$1" || return 0; local n=$1 w=$2; shift 2; launch "$@"; sleep "$w"; snap "$n"; }
film() { # name, wait before, seconds, args...
  want "$1" || return 0
  local n=$1 w=$2 l=$3; shift 3
  launch "$@"; sleep "$w"
  xcrun simctl io "$ID" recordVideo --codec h264 --force "shots/$n.mp4" >/dev/null 2>&1 & local P=$!
  sleep "$l"; kill -INT $P; wait $P 2>/dev/null || true
  where "$n"
}
shot 0-warm 20 -demo home
for p in ${PAPERS:-endpaper washi cyanotype}; do shot "1-home-$p" 7 -demo home -paper $p; done
shot 2-page 16 -demo page
shot 2-page-dark 14 -demo page -paper cyanotype -page https://news.ycombinator.com
shot 3-search 9 -demo search -words "paper mar"
shot 3-search-empty 7 -demo search
shot 3-search-sum 8 -demo search -words "18% * 240" -paper riso
shot 4-menu 17 -demo menu
film 2-open 1 13 -demo page -page https://example.com
film 2-brush 1 12 -demo page -page https://example.com -opening brush -paper riso
film 5-fold 7 10 -demo fold
film 7-shred 24 14 -demo shred
film 6-crumple 30 12 -demo crumple
shot 8-history 8 -demo library
shot 8-reader 8 -demo reader
shot 8-papers 10 -demo papers -paper sugar
xcrun simctl terminate "$ID" com.camren.deckle || true
xcrun simctl spawn "$ID" log show --last 9m --predicate 'process == "Deckle" AND messageType >= 16' --style compact 2>/dev/null | grep -iE "Press:|STALL|fatal|crash|exception|shader" | head -60 > shots/log.txt || true
if want tests; then
rm -rf /tmp/deckle-shots; mkdir -p /tmp/deckle-shots
xcodebuild -project Deckle.xcodeproj -scheme Deckle -destination "id=$ID" -derivedDataPath build-sim ARCHS=arm64 test-without-building 2>&1 \
  | grep -E "error:|passed|failed|Executed|LIST|PAGER|BAR|Crash" | tee shots/tests.txt || true
cp /tmp/deckle-shots/*.png shots/ || true
fi
ls -la shots | tail -40
cd shots; for f in *.png; do sips -Z 1100 "$f" >/dev/null 2>&1 || true; done

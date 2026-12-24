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
shot() { local n=$1 w=$2; shift 2; launch "$@"; sleep "$w"; snap "$n"; }
ONLY="${ONLY:-all}"
shot 0-warm 20 -demo home
for p in endpaper washi riso kraft herbarium sugar cyanotype carbon; do shot "1-home-$p" 6 -demo home -paper $p; done
shot 2-page 13 -demo page
shot 2-page-dark 13 -demo page -paper cyanotype -page https://news.ycombinator.com
shot 3-search 6 -demo search
shot 3-search-empty 6 -demo search -words ""
shot 3-search-sum 6 -demo search -words "18% * 240" -paper riso
shot 4-menu 13 -demo menu
shot 4-site 13 -demo site
launch -demo fold; sleep 9; for i in 1 2 3 4; do snap "5-fold-$i"; done; sleep 4; snap 5-fold-5
launch -demo desk; sleep 34; snap 6-desk
launch -demo shred; sleep 28.4; for i in 1 2 3 4 5 6 7 8; do snap "7-shred-$i"; done
shot 8-papers 8 -demo papers
shot 8-settings 6 -demo settings -paper herbarium
shot 8-history 6 -demo library
shot 8-bookmarks 6 -demo library -shelf 1 -paper washi
shot 8-reader 6 -demo reader
shot 8-reader-carbon 6 -demo reader -paper carbon
shot 8-onepager 7 -demo onepager
shot 9-private 6 -demo private
xcrun simctl terminate "$ID" com.camren.deckle || true
xcrun simctl spawn "$ID" log show --last 9m --predicate 'process == "Deckle" AND messageType >= 16' --style compact 2>/dev/null | grep -iE "Press:|fatal|crash|exception|shader" | head -20 > shots/log.txt || true
rm -rf /tmp/deckle-shots; mkdir -p /tmp/deckle-shots
xcodebuild -project Deckle.xcodeproj -scheme Deckle -destination "id=$ID" -derivedDataPath build-sim ARCHS=arm64 test-without-building 2>&1 \
  | grep -E "error:|passed|failed|Executed|LIST|PAGER|Crash" | tee shots/tests.txt || true
cp /tmp/deckle-shots/*.png shots/ || true
cd shots; for f in *.png; do sips -Z 1100 "$f" >/dev/null 2>&1 || true; done

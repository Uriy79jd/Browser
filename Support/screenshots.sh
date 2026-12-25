#!/bin/bash
# Builds for the simulator, photographs each screen with demo content, then runs the tests.
set -eo pipefail
xcodebuild -project Wisp.xcodeproj -scheme Wisp -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build-sim ARCHS=arm64 build-for-testing 2>&1 | grep -E "error:|BUILD"
ID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if x['name'].startswith('iPhone') and 'Pro' in x['name'] and 'Max' not in x['name']][-1])")
xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" -b >/dev/null
xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100
xcrun simctl spawn "$ID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl install "$ID" build-sim/Build/Products/Debug-iphonesimulator/Wisp.app
mkdir -p shots
xcrun simctl privacy "$ID" grant location com.camren.wisp || true
xcrun simctl location "$ID" set 48.86,2.35 || true
shot() { # name, wait, args...
  local n=$1 w=$2; shift 2
  xcrun simctl terminate "$ID" com.camren.wisp 2>/dev/null || true
  xcrun simctl launch "$ID" com.camren.wisp "$@" -AppleLanguages "(en)" -AppleLocale en_US >/dev/null
  sleep "$w"; xcrun simctl io "$ID" screenshot "shots/$n.png" >/dev/null
}
shot 0-warm 20 -demo home
for w in dawn day dusk night pearl rain ember grove reef dunes city paper blush ink; do shot "1-home-$w" 6 -demo home -world $w; done
for v in 0 1 2 3 4; do shot "2-veil-$v" 6 -demo veil -world dawn -veilstyle $v -hold YES; done
shot 3-page 14 -demo page -world dawn
shot 3-page-night 12 -demo page -world night
shot 4-search 7 -demo search -world dawn
shot 3-page-ember 14 -demo page -world ember -page https://news.ycombinator.com
shot 3-page-dark 14 -demo page -world night -page 'https://html.duckduckgo.com/html/?q=clouds&kae=d'
shot 3-page-apple 14 -demo page -world reef -page https://www.apple.com
shot 3-failed 10 -demo page -world grove -page https://nothing.invalid
shot 5-tabs 34 -demo tabs -world dusk
shot 5-tabs-paper 34 -demo tabs -world paper
shot 9-ask 14 -demo ask -world dawn
shot 6-customize 7 -demo customize -world dawn
shot 6-automatic 7 -demo customize -world dawn -mode day
shot 6-lightdark 7 -demo customize -world dawn -mode appearance
shot 7-settings 6 -demo settings -world pearl
shot 8-library 7 -demo library -world dawn
shot 9-reader 14 -demo reader -world dawn
shot 9-menu 14 -demo menu -world night
shot 10-brief 22 -demo brief -world dawn
xcrun simctl terminate "$ID" com.camren.wisp || true
xcrun simctl spawn "$ID" log show --last 6m --predicate 'process == "Wisp" AND messageType >= 16' --style compact 2>/dev/null | grep -iE "Art:|fatal|crash|exception" | head -20 > shots/log.txt || true
rm -rf /tmp/wisp-shots; mkdir -p /tmp/wisp-shots
xcodebuild -project Wisp.xcodeproj -scheme Wisp -destination "id=$ID" -derivedDataPath build-sim ARCHS=arm64 test-without-building 2>&1 \
  | grep -E "error:|passed|failed|Executed|LIST|ANSWER|MIND|Crash" | tee shots/tests.txt || true
cp /tmp/wisp-shots/*.png shots/ || true

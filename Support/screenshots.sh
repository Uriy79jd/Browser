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
send() { ( cd shots; rm -rf .git; git init -q -b wisp-shots; git add .; git -c user.name=github-actions -c user.email=actions@users.noreply.github.com commit -qm "$1"; git push -qf "$PUSH" wisp-shots ) || true; }
shot 0-warm 20 -demo home
for w in ${WORLDS:-dawn cotton storm peaks orbit meadow snowfall blossom glass mint plum}; do shot "1-home-$w" 6 -demo home -world $w; done
for v in ${VEILS:-5 6 7 8 9 10}; do shot "2-veil-$v" 6 -demo veil -world dawn -veilstyle $v -hold YES; done
shot 3-page 14 -demo page -world dawn
shot 3-page-dark 13 -demo page -world night -page 'https://html.duckduckgo.com/html/?q=clouds&kae=d'
shot 3-page-apple 13 -demo page -world reef -page https://www.apple.com
shot 3-failed 9 -demo page -world grove -page https://nothing.invalid
shot 4-search 7 -demo search -world dawn
shot 5-tabs 48 -demo tabs -world dusk
shot 6-customize 7 -demo customize -world dawn
shot 9-ask 14 -demo ask -world dawn
shot 9-menu 13 -demo menu -world night
send "pictures"
xcrun simctl terminate "$ID" com.camren.wisp || true
xcrun simctl spawn "$ID" log show --last 6m --predicate 'process == "Wisp" AND messageType >= 16' --style compact 2>/dev/null | grep -iE "Art:|fatal|crash|exception" | head -20 > shots/log.txt || true
rm -rf /tmp/wisp-shots; mkdir -p /tmp/wisp-shots
fresh() { xcrun simctl shutdown "$ID" || true; sleep 3; xcrun simctl boot "$ID" || true; xcrun simctl bootstatus "$ID" -b >/dev/null; sleep 8; }
check() { # what to run
  xcodebuild -project Wisp.xcodeproj -scheme Wisp -destination "id=$ID" -derivedDataPath build-sim ARCHS=arm64 "$@" test-without-building 2>&1 \
    | grep -E "error:|passed|failed|Executed|LIST|ANSWER|MIND|Crash" | grep -v "SetSurfaceNotify\|debugger version\|RBS assertion" | tee -a shots/tests.txt || true; }
: > shots/tests.txt
fresh; check -only-testing:WispUITests -retry-tests-on-failure -test-iterations 2
cp /tmp/wisp-shots/*.png shots/ || true; send "taps and swipes"
fresh; check -only-testing:WispTests -skip-testing:WispTests/WispTests/testRealListsCompile
cp /tmp/wisp-shots/*.png shots/ || true
send "pictures and tests"

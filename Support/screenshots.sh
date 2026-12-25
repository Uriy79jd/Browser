#!/bin/bash
# Builds for the simulator, photographs each screen with demo content, then runs the tests.
set -eo pipefail
which xcodegen >/dev/null || brew install xcodegen >/dev/null
xcodegen generate >/dev/null
xcodebuild -project Wisp.xcodeproj -scheme Wisp -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build-sim ARCHS=arm64 build-for-testing 2>&1 | grep -E "error:|BUILD"
ID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
print([x['udid'] for k in sorted(d) if 'iOS' in k for x in d[k] if x['name'].startswith('iPhone') and 'Pro' in x['name'] and 'Max' not in x['name']][-1])")
xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" -b >/dev/null
xcrun simctl spawn "$ID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
OUT="$PWD/out/$PART"; mkdir -p "$OUT" /tmp/wisp-shots
# Everyone adds to the same branch, each in a folder of their own.
send() {
  for try in 1 2 3 4 5 6; do
    rm -rf /tmp/branch; git clone -q --depth 1 -b wisp-shots "$PUSH" /tmp/branch || { mkdir -p /tmp/branch; git -C /tmp/branch init -q -b wisp-shots; git -C /tmp/branch remote add origin "$PUSH"; }
    ( cd /tmp/branch; find . -maxdepth 1 -type f -not -name '.git*' -delete; rm -rf "$PART"; mkdir "$PART"; cp -R "$OUT"/. "$PART"/; echo "${GITHUB_SHA::7} $1" > "$PART/state.txt"; git add -A
      git -c user.name=github-actions -c user.email=actions@users.noreply.github.com commit -qm "$PART $1 ${GITHUB_SHA::7}"; git push -q origin wisp-shots ) && return 0
    sleep $((RANDOM % 7 + 2))
  done
}
check() { # a name, then what to run
  local n=$1; shift
  xcodebuild -project Wisp.xcodeproj -scheme Wisp -destination "id=$ID" -derivedDataPath build-sim ARCHS=arm64 "$@" test-without-building > "$OUT/$n.log" 2>&1 || true
  grep -E "error:|' (passed|failed)|LIST|ANSWER|Crash" "$OUT/$n.log" | tee -a "$OUT/tests.txt" || true
  tail -c 60000 "$OUT/$n.log" > "$OUT/$n.tail"; mv "$OUT/$n.tail" "$OUT/$n.log"
  cp /tmp/wisp-shots/*.png "$OUT/" 2>/dev/null || true
  send "$n"
}
ui() { check "$1" "-only-testing:WispUITests/FlowTests/$1"; }
case "$PART" in
photos)
  xcrun simctl install "$ID" build-sim/Build/Products/Debug-iphonesimulator/Wisp.app
  xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100
  xcrun simctl privacy "$ID" grant location com.camren.wisp || true
  xcrun simctl location "$ID" set 48.86,2.35 || true
  mkdir -p shots
  shot() { # name, wait, args...
    local n=$1 w=$2; shift 2
    xcrun simctl terminate "$ID" com.camren.wisp 2>/dev/null || true
    xcrun simctl launch "$ID" com.camren.wisp "$@" -AppleLanguages "(en)" -AppleLocale en_US >/dev/null
    sleep "$w"; xcrun simctl io "$ID" screenshot "shots/$n.png" >/dev/null
  }
  shot 0-warm 20 -demo home
  for w in ${WORLDS:-dawn cotton storm peaks orbit meadow snowfall blossom glass mint plum}; do shot "1-home-$w" 6 -demo home -world $w; done
  for v in ${VEILS:-5 6 7 8 9 10}; do shot "2-veil-$v" 6 -demo veil -world dawn -veilstyle $v -hold YES; done
  shot 3-page 14 -demo page -world dawn
  shot 3-page-dark 13 -demo page -world night -page 'https://html.duckduckgo.com/html/?q=clouds&kae=d'
  shot 3-page-apple 13 -demo page -world reef -page https://www.apple.com
  shot 3-failed 9 -demo page -world grove -page https://nothing.invalid
  shot 4-search 14 -demo search -world dawn
  shot 5-tabs 48 -demo tabs -world dusk
  shot 6-customize 7 -demo customize -world dawn
  shot 9-ask 22 -demo ask -world dawn
  shot 9-menu 13 -demo menu -world night
  cp shots/*.png "$OUT/"; send done ;;
swipes) ui testSwipes ;;
reload) ui testReload; ui testLastTabAndKeyboard ;;
cards) ui testCards; ui testWelcome ;;
flows) ui testBrowseAskAndTabs; ui testMarvinReacts; check unit -only-testing:WispTests -skip-testing:WispTests/WispTests/testRealListsCompile ;;
esac

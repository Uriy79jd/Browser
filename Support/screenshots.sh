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
  xcodebuild -project Wisp.xcodeproj -scheme Wisp -destination "id=$ID" -derivedDataPath build-sim ARCHS=arm64 -test-timeouts-enabled YES -default-test-execution-time-allowance 420 -maximum-test-execution-time-allowance 540 "$@" test-without-building > "$OUT/$n.log" 2>&1 || true
  grep -E "error:|' (passed|failed)|LIST|ANSWER|Crash" "$OUT/$n.log" | tee -a "$OUT/tests.txt" || true
  tail -c 60000 "$OUT/$n.log" > "$OUT/$n.tail"; mv "$OUT/$n.tail" "$OUT/$n.log"
  cp /tmp/wisp-shots/*.png "$OUT/" 2>/dev/null || true
  xcrun simctl spawn "$ID" log show --last 6m --style compact --predicate 'eventMessage CONTAINS "WISPLOG"' 2>/dev/null | cut -c1-300 | tail -300 > "$OUT/$n.said" || true
  tail -1500 /tmp/wisp-shots/said.txt > "$OUT/said.txt" 2>/dev/null || true
  crashes; send "$n"
}
ui() { check "$1" "-only-testing:WispUITests/FlowTests/$1"; }
# If the app gets stuck, write down what it is busy with.
( n=0; hot=0; while [ $n -lt 5 ]; do sleep 4; P=$(pgrep -x Wisp | head -1); [ -z "$P" ] && { hot=0; continue; }; C=$(ps -o %cpu= -p "$P" | cut -d. -f1 | tr -d ' '); [ "${C:-0}" -gt 88 ] && hot=$((hot+1)) || hot=0
  [ $hot -ge 3 ] && { n=$((n+1)); hot=0; sample "$P" 2 -file /tmp/hang-$n.txt >/dev/null 2>&1; { date; echo "cpu $C"; head -420 /tmp/hang-$n.txt; } | cut -c1-260 > "$OUT/hang-$n.txt"; }; done ) &
crashes() { for f in ~/Library/Logs/DiagnosticReports/Wisp*.ips; do [ -f "$f" ] && head -c 60000 "$f" > "$OUT/$(basename "$f")"; done; return 0; }
if [ -n "$HUNT" ]; then send started; ui testCrossedOld; ui testCrossed; check unit -only-testing:WispTests -skip-testing:WispTests/WispTests/testRealListsCompile; ui testPickPair; ui testBackupScreens; ui testPickNight; ui testPickPairOld; exit 0; fi
case "$PART" in
one)      # everything that matters just now, on a single phone
  xcrun simctl install "$ID" build-sim/Build/Products/Debug-iphonesimulator/Wisp.app
  xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100
  xcrun simctl privacy "$ID" grant location com.camren.wisp || true
  mkdir -p shots
  shot() { local n=$1 w=$2; shift 2; xcrun simctl terminate "$ID" com.camren.wisp 2>/dev/null || true
    xcrun simctl launch "$ID" com.camren.wisp "$@" -AppleLanguages "(en)" -AppleLocale en_US >/dev/null; sleep "$w"; xcrun simctl io "$ID" screenshot "shots/$n.png" >/dev/null; }
  shot 0-warm 20 -demo home -world balloons
  shot 0-warm2 8 -demo home -world tide
  for w in falls lagoon canyon redwood moonsea sunflower snowfall dawn; do shot "n-$w" 6 -demo home -world $w; done
  shot n-eight 7 -demo home -world valley -many 1 -look icons
  shot n-pictures 7 -demo home -world milkyway -many 1 -look pictures
  shot n-dock4 7 -demo home -world milkyway -look dock
  shot n-dock8 7 -demo home -world lagoon -many 1 -look dock
  shot n-tiles 7 -demo home -world milkyway -many 1 -look tiles
  shot n-markspics 7 -demo library -part bookmarks -many 1 -world lagoon -look pictures
  shot n-markstiles 7 -demo library -part bookmarks -many 1 -world moonsea -look tiles
  shot n-marks 7 -demo library -part bookmarks -many 1 -world lagoon -look icons
  shot n-marksdark 7 -demo library -part bookmarks -many 1 -world moonsea
  shot n-hub 7 -demo hub -world lagoon
  shot n-talked 9 -demo talked -world milkyway
  shot n-history 7 -demo library -world milkyway
  shot n-private 5 -demo private
  shot n-store 6 -demo themes -world peaks
  cp shots/* "$OUT/"; send looks
  shot n-customize 7 -demo customize -world lagoon
  shot n-settings 7 -demo settings -world lagoon
  xcrun simctl terminate "$ID" com.camren.wisp || true
  cp shots/* "$OUT/"; send shots
  xcrun simctl io "$ID" recordVideo --codec h264 --force /tmp/store.mp4 & REC=$!
  ui testBookmarks; ui testOff; ui testMarvinDoes; kill -INT $REC; wait $REC || true
  avconvert --source /tmp/store.mp4 --output "$OUT/store.mp4" --preset Preset960x540 --replace || true; ls -la /tmp/store.mp4 "$OUT/store.mp4"; send store ;;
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
  shot 0-warm 25 -demo home
  for at in 0.30 0.60 0.85; do shot 7-melt-$at 17 -demo melt -at $at -world peaks; done
  film() { # name, seconds, args...
    local n=$1 w=$2; shift 2
    xcrun simctl terminate "$ID" com.camren.wisp 2>/dev/null || true
    xcrun simctl io "$ID" recordVideo --codec h264 --force "shots/$n.mp4" & local rec=$!
    xcrun simctl launch "$ID" com.camren.wisp "$@" -AppleLanguages "(en)" -AppleLocale en_US >/dev/null
    sleep "$w"; kill -INT $rec; wait $rec || true
  }
  film pour-page 26 -demo pour -world peaks
  film pour-home 26 -demo pour -page none -world night
  cp shots/*.png shots/*.mp4 "$OUT/"; send film
  shot 8-pull-1 17 -demo pull -at 0.5 -world dawn
  shot 8-pull-2 17 -demo pull -at 1.05 -world dawn
  shot 8-island 14 -demo island -world dawn
  cp shots/*.png shots/*.mp4 "$OUT/"; send first
  shot 4-search 14 -demo search -world night
  shot 6-customize 12 -demo customize -world night
  shot 9-ask 24 -demo ask -world dawn
  for w in ember cotton paper meadow snowfall falls; do shot "1-home-$w" 8 -demo home -world $w; done
  cp shots/*.png "$OUT/"; send done ;;
swipes) ui testSwipes ;;
reload) ui testReload; ui testLastTabAndKeyboard ;;
flows) send started; ui testChats; check unit -only-testing:WispTests -skip-testing:WispTests/WispTests/testRealListsCompile; ui testPanel; ui testPull ;;
esac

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
  xcrun simctl spawn "$ID" log show --last 6m --style compact --predicate 'eventMessage CONTAINS "WISPLOG"' 2>/dev/null | cut -c1-300 | tail -300 > "$OUT/$n.said" || true
  send "$n"
}
ui() { check "$1" "-only-testing:WispUITests/FlowTests/$1"; }
case "$PART" in
one)      # everything that matters just now, on a single phone
  xcrun simctl install "$ID" build-sim/Build/Products/Debug-iphonesimulator/Wisp.app
  xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100
  xcrun simctl privacy "$ID" grant location com.camren.wisp || true
  mkdir -p shots
  shot() { local n=$1 w=$2; shift 2; xcrun simctl terminate "$ID" com.camren.wisp 2>/dev/null || true
    xcrun simctl launch "$ID" com.camren.wisp "$@" -AppleLanguages "(en)" -AppleLocale en_US >/dev/null; sleep "$w"; xcrun simctl io "$ID" screenshot "shots/$n.png" >/dev/null; }
  shot 0-warm 20 -demo home -world balloons
  for w in dawn day dusk ember cotton pearl night rain storm peaks lanterns tide koi reef dunes meadow lavender grove bamboo snowfall blossom maple city arcade orbit lava glass blush plum ink foil marble agate crest mint paper contour facets; do shot "n-$w" 5 -demo home -world $w; done
  shot n-private 5 -demo private
  shot n-store 6 -demo themes -world peaks
  cp shots/* "$OUT/"; send looks
  shot n-customize 7 -demo customize -world crest
  shot n-settings 7 -demo settings -world crest
  xcrun simctl terminate "$ID" com.camren.wisp || true
  xcrun simctl io "$ID" recordVideo --codec h264 --force shots/move.mp4 & REC=$!
for w in rain snowfall blossom reef lanterns; do xcrun simctl terminate "$ID" com.camren.wisp || true; xcrun simctl launch "$ID" com.camren.wisp -demo home -world $w -AppleLanguages "(en)" -AppleLocale en_US >/dev/null; sleep 7; done; kill -INT $REC; wait $REC || true
  cp shots/* "$OUT/"; send shots
  xcrun simctl io "$ID" recordVideo --codec h264 --force "$OUT/store.mp4" & REC=$!
  ui testPanel; kill -INT $REC; wait $REC || true; send store ;;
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
  for w in ember cotton paper meadow snowfall glass; do shot "1-home-$w" 8 -demo home -world $w; done
  cp shots/*.png "$OUT/"; send done ;;
swipes) ui testSwipes ;;
reload) ui testReload; ui testLastTabAndKeyboard ;;
flows) ui testMarvinDoes; ui testPanel; check unit -only-testing:WispTests -skip-testing:WispTests/WispTests/testRealListsCompile ;;
esac

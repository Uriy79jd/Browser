set -x
xcodebuild -version; sw_vers
xcrun simctl list devicetypes | grep -i "duo\|iPhone 17\|iPhone 18" ; xcrun simctl list runtimes; xcrun simctl list devices | grep -i duo
ls /Applications | head -30; ls "$(xcode-select -p)/Applications" ; xcrun simctl help | head -80
which xcodegen >/dev/null || brew install xcodegen >/dev/null
if ! xcrun simctl list runtimes | grep -q "27.1"; then time xcodebuild -downloadPlatform iOS 2>&1 | tail -5; xcrun simctl list runtimes; fi
RT=$(xcrun simctl list runtimes -j | python3 -c "
import json,sys
r=[x for x in json.load(sys.stdin)['runtimes'] if x['isAvailable'] and any('Duo' in t['name'] for t in x.get('supportedDeviceTypes',[]))]
print(r[-1]['identifier'] if r else '')"); echo "RUNTIME $RT"
DT=$(xcrun simctl list devicetypes -j | python3 -c "import json,sys;print([x['identifier'] for x in json.load(sys.stdin)['devicetypes'] if 'Duo' in x['name']][-1])"); echo "TYPE $DT"
ID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']; r=[x['udid'] for k in d for x in d[k] if 'Duo' in x['name']]; print(r[0] if r else '')")
[ -z "$ID" ] && ID=$(xcrun simctl create Duo "$DT" $RT); echo "DEVICE $ID"
xcodegen generate >/dev/null
xcodebuild -project Wisp.xcodeproj -scheme Wisp -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build-sim ARCHS=arm64 build 2>&1 | grep -E "error:|BUILD"
time (xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" -b | tail -2)
xcrun simctl io "$ID" enumerate | head -60
xcrun simctl install "$ID" build-sim/Build/Products/Debug-iphonesimulator/Wisp.app
xcrun simctl launch "$ID" com.camren.wisp -demo home -world peaks -AppleLanguages "(en)" -AppleLocale en_US; sleep 20
xcrun simctl io "$ID" screenshot --display=primary out/closed-home.png; xcrun simctl io "$ID" screenshot --display=primary-1 out/open-home0.png
HUB=$(find "$(xcode-select -p)" /Applications -maxdepth 5 -iname "*Device*Hub*.app" -o -maxdepth 5 -iname "Simulator.app" 2>/dev/null | head -3); echo "HUB $HUB"
echo "$HUB" | while read -r a; do open "$a" --args -CurrentDeviceUDID "$ID"; done; sleep 25; screencapture -x out/mac.png || true
osascript -e 'tell application "System Events" to get name of every process whose background only is false'
cat > /tmp/ax.applescript <<'A'
on run argv
  tell application "System Events"
    set out to ""
    repeat with p in (every process whose background only is false)
      set n to name of p
      if n contains "Hub" or n contains "Simulator" then
        set frontmost of p to true
        delay 1
        repeat with w in windows of p
          set out to out & "WINDOW " & (name of w) & linefeed
          repeat with e in (entire contents of w)
            try
              set out to out & (role of e) & " | " & (description of e) & " | " & (name of e) & " | " & (value of attribute "AXIdentifier" of e) & linefeed
            end try
          end repeat
        end repeat
        repeat with m in menu bar items of menu bar 1 of p
          set out to out & "MENU " & (name of m) & ": "
          try
            set out to out & (name of every menu item of menu 1 of m as string)
          end try
          set out to out & linefeed
        end repeat
      end if
    end repeat
    return out
  end tell
end run
A
osascript /tmp/ax.applescript | head -200

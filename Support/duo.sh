set -x
export DEVELOPER_DIR=$(ls -d /Applications/Xcode_27.3*.app | sort | tail -1)/Contents/Developer; xcodebuild -version
which xcodegen >/dev/null || brew install xcodegen >/dev/null
xcrun simctl list runtimes | grep iOS
if ! xcrun simctl list runtimes | grep -q "iOS 27.3"; then
  time (xcodebuild -downloadPlatform iOS > /tmp/dl.txt 2>&1 || xcodebuild -downloadPlatform iOS >> /tmp/dl.txt 2>&1); tail -c 600 /tmp/dl.txt; xcrun simctl list runtimes | grep iOS
fi
RT=$(xcrun simctl list runtimes -j | python3 -c "
import json,sys
r=[x for x in json.load(sys.stdin)['runtimes'] if x['isAvailable'] and x['name'].startswith('iOS') and any('Duo' in t['name'] for t in x.get('supportedDeviceTypes',[]))]
r.sort(key=lambda x:[int(v) for v in x['version'].split('.')]); print(r[-1]['identifier'] if r else '')"); echo "RUNTIME $RT"
ID=$(xcrun simctl create DuoTest com.apple.CoreSimulator.SimDeviceType.iPhone-Duo "$RT"); echo "DEVICE $ID"
xcodegen generate >/dev/null
xcodebuild -downloadComponent MetalToolchain 2>&1 | tail -c 300
xcodebuild -project Wisp.xcodeproj -scheme Wisp -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build-sim ARCHS=arm64 build-for-testing 2>&1 | grep -E "error:|BUILD"
time (xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" -b | tail -1)
mkdir -p /tmp/duo-shots
( set +x; while true; do for w in /tmp/duo-shots/want-*; do [ -e "$w" ] || continue; n=${w##*want-}
  for d in primary primary-1; do xcrun simctl io "$ID" screenshot --display=$d "/tmp/duo-shots/$n-$d.png" >/dev/null 2>&1; done; rm -f "$w"; done; sleep 0.15; done ) &
LOOP=$!
for t in ${TESTS:-testBook testClosed testOpen testUpright}; do
  xcodebuild -project Wisp.xcodeproj -scheme Wisp -destination "id=$ID" -derivedDataPath build-sim ARCHS=arm64 -only-testing:WispUITests/DuoTests/$t test-without-building 2>&1 | grep -E "error:|' (passed|failed|skipped)|skipped"
done
kill $LOOP; cp /tmp/duo-shots/measure.txt out/measure.txt; cd /tmp/duo-shots; for f in *.png; do sips -Z 1000 -s format jpeg "$f" --out "$OLDPWD/out/${f%.png}.jpg" >/dev/null; done; ls -la

#!/bin/bash
# Game Shelf's App Store screenshots (servicehouse recipe, 2026-12-10). Runs on mini2 in a checkout of the commit:
#   app/ios/tools/appstore-shots.sh <simulator UDID> <out folder>
# The simulator is an iPhone 17 Pro Max on the standard iOS runtime (the iPhone Duo's screen is the wrong shape):
#   xcrun simctl create gameshelf-shots com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max com.apple.CoreSimulator.SimRuntime.iOS-27-2
# Signed ad hoc (not CODE_SIGNING_ALLOWED=NO) so the simulator honors the App Group and the widget sees the results.
# The test (AppUITests/TapTest.testAppStoreShots) takes every picture, the widget's on the first Home Screen page
# (the test runner's icon lands on the last). Waits in line for one of mini2's test slots (ServiceHouse's test-slot.py),
# which stops it after 30 minutes; shuts down only its own simulator.
set -u
U="$1"; OUT="$2"
APP="$(cd "$(dirname "$0")/../App" && pwd)"
SLOT="$HOME/Library/Application Support/servicehouse/phone/test-slot.py"
mkdir -p "$OUT" || exit 1   # an out folder on a drive that isn't mounted
/usr/bin/python3 "$SLOT" --kind simulator --cap 1800 --who "gameshelf shots" -- /bin/bash -s "$U" "$OUT" "$APP" <<'INNER'
U="$1"; OUT="$2"; APP="$3"
xcrun simctl boot "$U" 2>/dev/null; xcrun simctl bootstatus "$U" -b >/dev/null
xcrun simctl ui "$U" appearance dark
xcrun simctl status_bar "$U" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
cd "$APP"
TEST_RUNNER_GS_SNAP_DIR="$OUT" TEST_RUNNER_GS_APPSTORE_SHOTS=1 xcodebuild test -project App.xcodeproj -scheme App \
  -destination id="$U" -only-testing:AppUITests/TapTest/testAppStoreShots -derivedDataPath "$OUT/dd" \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= > "$OUT/xcodebuild.log" 2>&1
echo "xcodebuild exit $?"
xcrun simctl shutdown "$U"
INNER
RC=$?
[ $RC = 124 ] && xcrun simctl shutdown "$U"   # stopped at the cap, before its own shutdown
[ $RC = 75 ] && exit 75                       # no slot came free, so nothing ran
grep -E "WIDGET STEP MISSING|Test Case.*(passed|failed)" "$OUT/xcodebuild.log"
ls "$OUT"/*.png

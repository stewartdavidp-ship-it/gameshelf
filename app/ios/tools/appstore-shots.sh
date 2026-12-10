#!/bin/bash
# Game Shelf's App Store screenshots (servicehouse recipe, 2026-12-10). Runs on mini2 in a checkout of the commit:
#   app/ios/tools/appstore-shots.sh <simulator UDID> <out folder>
# The simulator is an iPhone 17 Pro Max on the standard iOS runtime (the iPhone Duo's screen is the wrong shape):
#   xcrun simctl create gameshelf-shots com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max com.apple.CoreSimulator.SimRuntime.iOS-27-2
# Signed ad hoc (not CODE_SIGNING_ALLOWED=NO) so the simulator honors the App Group and the widget sees the results.
# The test (AppUITests/TapTest.testAppStoreShots) takes the app's pictures and adds the widget; the widget picture is
# taken here, after the test runner (which iOS puts on the Home Screen) is removed. Takes the shared simulator lock;
# shuts down only its own simulator.
set -u
U="$1"; OUT="$2"
APP="$(cd "$(dirname "$0")/../App" && pwd)"
LOCK="$HOME/Library/Application Support/servicehouse/sim-test.lock"
mkdir -p "$OUT"
/usr/bin/lockf -t 7200 "$LOCK" /bin/bash -s "$U" "$OUT" "$APP" <<'INNER'
U="$1"; OUT="$2"; APP="$3"
xcrun simctl boot "$U" 2>/dev/null; xcrun simctl bootstatus "$U" -b >/dev/null
xcrun simctl ui "$U" appearance dark
xcrun simctl status_bar "$U" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
cd "$APP"
TEST_RUNNER_GS_SNAP_DIR="$OUT" TEST_RUNNER_GS_APPSTORE_SHOTS=1 xcodebuild test -project App.xcodeproj -scheme App \
  -destination id="$U" -only-testing:AppUITests/TapTest/testAppStoreShots -derivedDataPath "$OUT/dd" \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= > "$OUT/xcodebuild.log" 2>&1
echo "xcodebuild exit $?"
RUNNER=$(xcrun simctl listapps "$U" 2>/dev/null | grep -o '"[^"]*xctrunner"' | head -1 | tr -d '"')
[ -n "$RUNNER" ] && xcrun simctl uninstall "$U" "$RUNNER"
sleep 8
xcrun simctl io "$U" screenshot "$OUT/appstore-2-widget.png" >/dev/null
xcrun simctl shutdown "$U"
INNER
grep -E "WIDGET STEP MISSING|Test Case.*(passed|failed)" "$OUT/xcodebuild.log"
ls "$OUT"/*.png

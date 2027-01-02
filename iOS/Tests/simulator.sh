#!/bin/bash
# Build Cricket for a simulator, speak to it from a file and save screenshots.
set -euo pipefail
cd "$(dirname "$0")/../.."
id=com.bryce.cricket.ios
shots=$PWD/.build/shots
rm -rf "$shots" .build/{setup,walkthrough}.xcresult && mkdir -p "$shots"
say -o .build/trail.aiff "Let's meet at the trailhead at eight. I'll bring the coffee."
afconvert -f WAVE -d LEI16@16000 -c 1 .build/trail.aiff .build/trail.wav

device=${DEVICE:-iPhone 17 Pro}
# Build first. A booting simulator would compete for the same few cores.
xcodebuild build-for-testing -project iOS/Cricket.xcodeproj -scheme Cricket \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/ios-derived -quiet ARCHS=arm64
udid=$(xcrun simctl create Cricket-test "$device")
trap 'xcrun simctl delete "$udid" >/dev/null 2>&1 || true' EXIT
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4
xcrun simctl install "$udid" .build/ios-derived/Build/Products/Debug-iphonesimulator/Cricket.app
xcrun simctl privacy "$udid" grant microphone "$id"
xcrun simctl spawn "$udid" pluginkit -m -v -p com.apple.keyboard-service || true
ls -R .build/ios-derived/Build/Products/Debug-iphonesimulator/Cricket.app/PlugIns
codesign -d --entitlements - .build/ios-derived/Build/Products/Debug-iphonesimulator/Cricket.app/PlugIns/CricketKeyboard.appex || true
# Skip Apple's tips. The test turns on the Cricket keyboard in Settings.
xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
walk() {
  TEST_RUNNER_CRICKET_REPLAY=$PWD/.build/trail.wav TEST_RUNNER_CRICKET_SHOTS=$shots \
    xcodebuild test-without-building -project iOS/Cricket.xcodeproj -scheme Cricket \
    -destination "id=$udid" -derivedDataPath .build/ios-derived -parallel-testing-enabled NO "$@"
}
# Turn the keyboard on in Settings first. If Apple moves that page, turn it on
# directly so the keyboard itself still gets tested, and report the failure.
setup=0
walk -resultBundlePath .build/setup.xcresult -only-testing:CricketUITests/Walkthrough/test1Setup || setup=$?
if [[ $setup != 0 ]]; then
  xcrun simctl spawn "$udid" defaults write -g AppleKeyboards -array "en_US@sw=QWERTY;hw=Automatic" "$id.keyboard" "emoji@sw=Emoji"
  xcrun simctl spawn "$udid" pluginkit -e use -i "$id.keyboard" || true
  xcrun simctl shutdown "$udid" && xcrun simctl boot "$udid" && xcrun simctl bootstatus "$udid" -b
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4
fi
walk -resultBundlePath .build/walkthrough.xcresult -skip-testing:CricketUITests/Walkthrough/test1Setup "$@"
ls "$shots"
exit "$setup"

#!/bin/bash
# Build Cricket for a simulator, speak to it from a file and save screenshots.
set -euo pipefail
cd "$(dirname "$0")/../.."
id=com.bryce.cricket.ios
shots=$PWD/.build/shots
rm -rf "$shots" .build/walkthrough.xcresult && mkdir -p "$shots"
say -o .build/trail.aiff "Let's meet at the trailhead at eight. I'll bring the coffee."
afconvert -f WAVE -d LEI16@16000 -c 1 .build/trail.aiff .build/trail.wav

device=${DEVICE:-iPhone 17 Pro}
udid=$(xcrun simctl create Cricket-test "$device")
trap 'xcrun simctl delete "$udid" >/dev/null 2>&1 || true' EXIT
xcrun simctl boot "$udid"
xcodebuild build-for-testing -project iOS/Cricket.xcodeproj -scheme Cricket \
  -destination "id=$udid" -derivedDataPath .build/ios-derived -quiet
xcrun simctl bootstatus "$udid" -b
xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4
xcrun simctl install "$udid" .build/ios-derived/Build/Products/Debug-iphonesimulator/Cricket.app
xcrun simctl privacy "$udid" grant microphone "$id"
# Turn on the Cricket keyboard the way Settings does, and skip Apple's tips.
xcrun simctl spawn "$udid" defaults write -g AppleKeyboards -array "$id.keyboard" "en_US@sw=QWERTY;hw=Automatic"
xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
TEST_RUNNER_CRICKET_REPLAY=$PWD/.build/trail.wav TEST_RUNNER_CRICKET_SHOTS=$shots \
  xcodebuild test-without-building -project iOS/Cricket.xcodeproj -scheme Cricket \
  -destination "id=$udid" -derivedDataPath .build/ios-derived \
  -resultBundlePath .build/walkthrough.xcresult -parallel-testing-enabled NO "$@"
ls "$shots"

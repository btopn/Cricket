#!/bin/bash
set -euo pipefail
app=${1:?Expected an app path}
team=${2:?Expected a Developer ID team}
version=${3:?Expected a version}
[[ "$team" =~ ^[A-Z0-9]{10}$ ]]
plist="$app/Contents/Info.plist"
test "$(plutil -extract CFBundleIdentifier raw "$plist")" = com.bryce.cricket.dictation
test "$(plutil -extract CFBundleShortVersionString raw "$plist")" = "$version"
test "$(lipo -archs "$app/Contents/MacOS/Cricket")" = arm64
test ! -e "$app/Contents/embedded.provisionprofile"
codesign --verify --strict --verbose=2 "$app"
details=$(codesign -dvvv "$app" 2>&1)
grep -F 'Authority=Developer ID Application:' <<< "$details"
grep -Fx "TeamIdentifier=$team" <<< "$details"
grep -E '^CodeDirectory .*flags=.*runtime' <<< "$details"
grep '^Timestamp=' <<< "$details"
codesign -d --entitlements - --xml "$app" | plutil -convert json -o - - |
  python3 -c 'import json,sys; sys.exit(json.load(sys.stdin) != {"com.apple.security.device.audio-input":True})'
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=4 "$app"

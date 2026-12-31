#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n Runtime/release.sh
bash -n Runtime/verify-release.sh
plutil -lint Runtime/Cricket.entitlements
stage=$(mktemp -d "$PWD/.build/check-distribution.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto -x -k dist/Cricket-macOS-arm64.zip "$stage"
app="$stage/Cricket.app"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
codesign --force --sign - --options runtime --entitlements Runtime/Cricket.entitlements "$app"
codesign --verify --strict "$app"
codesign -dvv "$app" 2>&1 | grep -E '^CodeDirectory .*flags=.*runtime'
codesign -d --entitlements - --xml "$app" | plutil -convert json -o - - |
  python3 -c 'import json,sys; sys.exit(json.load(sys.stdin) != {"com.apple.security.device.audio-input":True})'
"$app/Contents/MacOS/Cricket" --test .build/test.wav
if bash Runtime/verify-release.sh "$app" ABCDE12345 "$version"; then
  echo "An ad hoc build passed distribution checks" >&2
  exit 1
fi
echo "Hardened runtime speech test passed and ad hoc release blocked"

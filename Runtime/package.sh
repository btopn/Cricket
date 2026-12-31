#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../dist"
app=Cricket.app
zip=Cricket-macOS-arm64.zip
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
if [[ ${GITHUB_REF_TYPE:-} == tag && ${GITHUB_REF_NAME:-} != "v$version" ]]; then
  echo "Tag does not match Cricket version $version" >&2
  exit 1
fi
codesign --verify --strict "$app"
codesign -dv "$app" 2>&1 | grep -Fx 'Signature=adhoc'
test ! -e "$app/Contents/embedded.provisionprofile"
test "$(lipo -archs "$app/Contents/MacOS/Cricket")" = arm64
ditto -c -k --norsrc --keepParent "$app" "$zip"
shasum -a 256 "$zip" > "$zip.sha256"
shasum -a 256 -c "$zip.sha256"

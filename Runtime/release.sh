#!/bin/bash
# The CI artifact is never published directly. All signing happens in Keychain.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
run=${1:?Supply the successful Release workflow run ID}
team=${APPLE_TEAM_ID:?Set APPLE_TEAM_ID to the distribution team ID}
profile=${NOTARY_PROFILE:-Cricket}
[[ "$team" =~ ^[A-Z0-9]{10}$ && "$run" =~ ^[0-9]+$ ]]
identity=$(security find-identity -v -p codesigning |
  awk -v team="($team)\"" '/"Developer ID Application: / && index($0, team) {print $2}')
if ! [[ "$identity" =~ ^[A-F0-9a-f]{40}$ ]]; then
  echo "Expected exactly one valid Developer ID Application identity for $team" >&2
  exit 1
fi
xcrun notarytool history --keychain-profile "$profile" >/dev/null
repo=btopn/Cricket
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
tag=v$version
sha=$(git rev-parse HEAD)
test -z "$(git status --porcelain)"
test "$(git rev-parse "$tag^{commit}")" = "$sha"
metadata=$(gh api "repos/$repo/actions/runs/$run" --jq '[.path,.event,.head_branch,.head_sha,.conclusion]|join(" ")')
test "$metadata" = ".github/workflows/release.yml push $tag $sha success"
mkdir -p .build
stage=$(mktemp -d "$PWD/.build/release-$version.XXXXXX")
echo "Release files and Apple submission status in $stage"
gh run download "$run" --repo "$repo" -n macos-arm64 -D "$stage"
cd "$stage"
zip=Cricket-macOS-arm64.zip
app=Cricket.app
shasum -a 256 -c "$zip.sha256"
ditto -x -k "$zip" input
cd input
codesign --verify --strict "$app"
codesign -dv "$app" 2>&1 | grep -Fx 'Signature=adhoc'
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = com.bryce.cricket.dictation
test "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" = "$version"
codesign --force --options runtime --timestamp --sign "$identity" \
  --entitlements "$root/Runtime/Cricket.entitlements" "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" ../submission.zip
xcrun notarytool submit ../submission.zip --keychain-profile "$profile" --wait \
  --output-format json | tee ../submission.json
test "$(plutil -extract status raw ../submission.json)" = Accepted
xcrun stapler staple "$app"
ditto -c -k --keepParent "$app" "$zip"
ditto -x -k "$zip" ../final
bash "$root/Runtime/verify-release.sh" "../final/$app" "$team" "$version"
shasum -a 256 "$zip" > "$zip.sha256"
dmg=Cricket-macOS-arm64.dmg
bash "$root/Runtime/Installer/build.sh" "$app" "$dmg" "$identity" "$profile" "$team" "$version"
gh release create "$tag" "$dmg" "$dmg.sha256" "$zip" "$zip.sha256" --repo "$repo" --verify-tag \
  --title "Cricket $tag" --generate-notes --notes "Developer ID signed and notarized by Apple for Apple silicon Macs running macOS 14 or later.

Open [**$dmg**](https://github.com/$repo/releases/download/$tag/$dmg), drag Cricket into Applications, then eject the disk image. Open Cricket and press **Option + Space** to dictate locally with Telegram’s TinyASR.

[Installation](https://github.com/$repo/blob/$tag/README.md#install) · [User guide](https://github.com/$repo/blob/$tag/GUIDE.md) · [Memory and speed](https://github.com/$repo/blob/$tag/README.md#memory-and-speed) · [Buy me a coffee](https://buymeacoffee.com/btopn)"

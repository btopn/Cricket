#!/bin/bash
# Called by release.sh from the staging directory with the stapled app.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
app=${1:?Expected a stapled application}
dmg=${2:?Expected output DMG path}
identity=${3:?Expected Developer ID identity}
profile=${4:?Expected notarytool profile}
team=${5:?Expected team identifier}
version=${6:?Expected release version}
work=$(mktemp -d "$PWD/installer.XXXXXX")
python3 -m venv "$work/venv"
"$work/venv/bin/python" -m pip install --no-deps -r "$here/requirements.txt"
swift "$here/Backdrop.swift" "$work"
"$work/venv/bin/dmgbuild" -s "$here/layout.py" -Dapp="$app" \
  -Dbackground="$work/background.png" Cricket "$dmg"
bash "$here/check-contents.sh" "$dmg" "$team" "$version"
codesign --sign "$identity" --timestamp --identifier com.bryce.cricket.dictation.dmg "$dmg"
codesign --verify --strict "$dmg"
xcrun notarytool submit "$dmg" --keychain-profile "$profile" --wait \
  --output-format json | tee "$work/notary.json"
test "$(plutil -extract status raw "$work/notary.json")" = Accepted
xcrun stapler staple "$dmg"
xcrun stapler validate "$dmg"
codesign --verify --strict "$dmg"
spctl --assess --type open --context context:primary-signature -vv "$dmg"
shasum -a 256 "$dmg" > "$dmg.sha256"

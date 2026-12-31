#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
python3 fetch.py
engine=.build/engine
bash Runtime/build.sh
app=dist/Cricket.app
res="$app/Contents/Resources"
mkdir -p "$res" "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
cp Sounds/Cricket{Start,Stop}.wav "$res/"
cp LICENSE "$res/Cricket-LICENSE"
cp Runtime/NOTICE Catalog.json "$engine/LICENSE" "$engine/README.md" Silero-LICENSE "$res/"
for file in "$engine"/models/*.gz; do gzip -dc "$file" > "$res/$(basename "$file" .gz)"; done
xcrun actool Cricket.icon --compile "$res" --app-icon Cricket \
  --platform macosx --target-device mac --minimum-deployment-target "$MACOSX_DEPLOYMENT_TARGET" \
  --output-partial-info-plist .build/icon-info.plist --output-format human-readable-text
/usr/libexec/PlistBuddy -c "Merge .build/icon-info.plist" "$app/Contents/Info.plist"
test -s "$res/Assets.car"
test -s "$res/Cricket.icns"
swift Icon.swift
cp .build/Mark.png "$res/"
swiftc -O -target arm64-apple-macos14.0 -swift-version 5 -import-objc-header "$engine/include/tinyasr.h" Sources/*.swift .build/libcricket.a -o "$app/Contents/MacOS/Cricket"
bash Runtime/sign.sh "$app"

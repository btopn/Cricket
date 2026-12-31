#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp dist/Cricket.app/Contents/Resources/{en-ru-uk.tzf,silero_vad.onnx,Catalog.json} "$tmp/"
say -o "$tmp/speech.aiff" "Hello from Cricket. This is a test of voice dictation."
afconvert -f WAVE -d LEI16@16000 -c 1 "$tmp/speech.aiff" "$tmp/speech.wav"
swiftc -swift-version 5 -import-objc-header .build/engine/include/tinyasr.h Sources/{App,Engine,LiveTyping,Views,Floating,Models,Panels,Recents,HistoryLock,Signal,Shortcut}.swift Tests/Import.swift .build/libcricket.a -o "$tmp/CricketImportTest"
extra=()
if [[ -f .build/fixture/fr-de.tzf ]]; then extra+=("$PWD/.build/fixture/fr-de.tzf"); fi
"$tmp/CricketImportTest" "$tmp" import ${extra[@]+"${extra[@]}"}
"$tmp/CricketImportTest" "$tmp" restore

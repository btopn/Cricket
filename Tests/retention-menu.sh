#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
cp dist/Cricket.app/Contents/Resources/{Mark.png,Catalog.json,CricketStart.wav,CricketStop.wav} .build/
swiftc -swift-version 5 -import-objc-header .build/engine/include/tinyasr.h Sources/{App,Engine,LiveTyping,Views,Floating,Models,Panels,Recents,HistoryLock,Signal,Shortcut}.swift Tests/RetentionMenu.swift .build/libcricket.a -o .build/retention-menu
.build/retention-menu

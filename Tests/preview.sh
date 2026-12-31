#!/bin/bash
set -eu
cp dist/Cricket.app/Contents/Resources/{Mark.png,Catalog.json,en-ru-uk.tzf} .build/
swiftc -swift-version 5 -import-objc-header .build/engine/include/tinyasr.h Sources/{App,Engine,LiveTyping,Views,Floating,Models,Panels,Recents,HistoryLock,Signal,Shortcut}.swift Tests/Preview.swift .build/libcricket.a -o .build/preview
.build/preview
sips -Z 800 .build/preview.png --out .build/small.png

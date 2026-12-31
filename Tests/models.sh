#!/bin/bash
set -eu
cp Catalog.json .build/
cp dist/Cricket.app/Contents/Resources/{en-ru-uk.tzf,silero_vad.onnx} .build/
swiftc -swift-version 5 -import-objc-header .build/engine/include/tinyasr.h Sources/{App,Engine,LiveTyping,Views,Floating,Models,Panels,Recents,HistoryLock,Signal,Shortcut}.swift Tests/ModelTest.swift .build/libcricket.a -o .build/models-test
.build/models-test

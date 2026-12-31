#!/bin/bash
set -eu
mkdir -p .build/motion
cp Sounds/Cricket{Start,Stop}.wav .build/
cp dist/Cricket.app/Contents/Resources/{Mark.png,Catalog.json} .build/
if [[ ${CHECK_LIVE:-0} == 1 ]]; then cp dist/Cricket.app/Contents/Resources/{en-ru-uk.tzf,silero_vad.onnx} .build/; fi
swiftc -swift-version 5 -import-objc-header .build/engine/include/tinyasr.h Sources/{App,Engine,LiveTyping,Views,Floating,Models,Panels,Recents,HistoryLock,Signal,Shortcut}.swift Tests/{Lifecycle,Feedback}.swift .build/libcricket.a -o .build/lifecycle
.build/lifecycle

#!/bin/bash
set -eu
say -o .build/test.aiff 'Hello from Cricket. This is a test of voice dictation.'
afconvert -f WAVE -d LEI16@16000 -c 1 .build/test.aiff .build/test.wav
dist/Cricket.app/Contents/MacOS/Cricket --test .build/test.wav
swiftc -swift-version 5 -import-objc-header .build/engine/include/tinyasr.h Sources/Engine.swift Tests/Rewrite.swift .build/libcricket.a -o .build/rewrite
python3 Tests/mock.py

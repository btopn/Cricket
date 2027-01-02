#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
mkdir -p .build
swiftc -swift-version 5 iOS/Shared/LiveDraft.swift iOS/App/WaveFile.swift iOS/Tests/Logic.swift -o .build/ios-logic
.build/ios-logic

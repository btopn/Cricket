#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -O -target arm64-apple-macos14.0 Sources/Recents.swift Sources/HistoryLock.swift Tests/HistorySoak.swift -o .build/history-soak
.build/history-soak > .build/history-soak.csv
cat .build/history-soak.csv

#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -target arm64-apple-macos14.0 Sources/{Recents,HistoryLock}.swift Tests/HistoryProtection.swift -o .build/protection
.build/protection

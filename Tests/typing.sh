#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
files=()
for file in Sources/*.swift; do
  [[ $file == */Main.swift ]] || files+=("$file")
done
swiftc -swift-version 5 -import-objc-header .build/engine/include/tinyasr.h "${files[@]}" Tests/TypingFixture.swift .build/libcricket.a -o .build/typing-fixture
.build/typing-fixture

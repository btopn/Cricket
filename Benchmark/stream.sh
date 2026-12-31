#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
clang++ -std=c++17 -O2 -I.build/engine/include Benchmark/stream.cpp .build/libcricket.a -o .build/stream
for mode in live file; do
  .build/stream "$mode" < .build/bench/ids > ".build/$mode.events"
done
python3 Benchmark/stream.py

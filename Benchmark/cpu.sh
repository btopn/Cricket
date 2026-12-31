#!/bin/bash
set -eu
cd "$(dirname "$0")/../.build/bench"
src=whisper.cpp-1.9.6
cmake -S "$src" -B plain -DCMAKE_BUILD_TYPE=Release -DWHISPER_BUILD_EXAMPLES=OFF -DWHISPER_BUILD_TESTS=OFF -DGGML_CCACHE=OFF -DGGML_METAL=OFF -DBUILD_SHARED_LIBS=ON >plain.log 2>&1
cmake --build plain --target whisper -j 6 >>plain.log 2>&1
clang++ -O3 -std=c++17 ../../Benchmark/bench.cpp -I../engine/include ../engine/target/release/libtinyasr.a -I"$src/include" -I"$src/ggml/include" -Lplain/bin -Wl,-rpath,"$PWD/plain/bin" -lwhisper -o no-metal
for model in tiny base small; do
  ./no-metal "$model" cpu 4 1 < ids > "runs/$model-plain-4-1.tsv" 2> "runs/$model-plain-4-1.log"
  tail -3 "runs/$model-plain-4-1.tsv"
done

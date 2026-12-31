#!/bin/bash
set -eu
cd "$(dirname "$0")/../.build/bench"
src=whisper.cpp-1.9.6
clang++ -O3 -std=c++17 ../../Benchmark/bench.cpp -I../engine/include ../engine/target/release/libtinyasr.a -I"$src/include" -I"$src/ggml/include" -Lrelease/bin -Wl,-rpath,"$PWD/release/bin" -lwhisper -o compare
mkdir -p runs
function measure_model {
  name="$1-$2-$3-$4"
  echo "$name"
  ./compare "$@" < ids > "runs/$name.tsv" 2> "runs/$name.log"
  tail -3 "runs/$name.tsv"
}
measure_model asr cpu 4 4
for engine in metal cpu; do
  for name_model in tiny base small; do
    measure_model "$name_model" "$engine" 4 1
  done
done
measure_model asr cpu 1 4
measure_model asr cpu 4 1

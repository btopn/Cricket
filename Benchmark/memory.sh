#!/bin/bash
set -eu
cd "$(dirname "$0")/../.build/bench"
rustc --edition=2024 --crate-type staticlib -O -C panic=abort --extern tinyasr=../engine/target/release/libtinyasr.rlib ../../Benchmark/pages.rs -o libpages.a
for variant in stock pages; do
  lib=../engine/target/release/libtinyasr.a
  if [[ "$variant" == pages ]]; then lib=libpages.a; fi
  clang++ -std=c++17 -DTINY_ONLY -O3 ../../Benchmark/bench.cpp -I../engine/include "$lib" -o "$variant"
  "./$variant" asr cpu 4 4 <ids > "runs/asr-$variant-4-4.tsv"
  tail -3 "runs/asr-$variant-4-4.tsv"
done

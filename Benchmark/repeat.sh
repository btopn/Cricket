#!/bin/bash
set -eu
cd "$(dirname "$0")/../.build/bench"
mkdir -p repeat
for pair in pages2 stock2 stock3 pages3; do
  tool=${pair%?}
  "./$tool" asr cpu 4 4 <ids > "repeat/$pair.tsv"
  cmp <(cut -f7- "repeat/$pair.tsv") <(cut -f7- runs/asr-stock-4-4.tsv)
  tail -3 "repeat/$pair.tsv"
done

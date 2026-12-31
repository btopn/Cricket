#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
variant=$1
dest=.build/stress-$variant
mkdir -p "$dest"
cp dist/Cricket.app/Contents/Resources/{Mark.png,Catalog.json,CricketStart.wav,CricketStop.wav,en-ru-uk.tzf,silero_vad.onnx} "$dest/"
python3 Tests/fixtures.py
export MACOSX_DEPLOYMENT_TARGET=14.0
case "$variant" in
  final|soak) lib=.build/libcricket.a ;;
  stock|pages)
    (cd .build/engine && cargo build --release --features c-api)
    lib=.build/engine/target/release/libtinyasr.a
    if [[ $variant = pages ]]; then
      lib=.build/libpages.a
      rustc --edition=2024 --crate-type staticlib -O -C panic=abort --extern tinyasr=.build/engine/target/release/libtinyasr.rlib Benchmark/pages.rs -o "$lib"
    fi ;;
  *) exit 2 ;;
esac
files=()
for f in Sources/*.swift; do
  [[ $f == */Main.swift ]] || files+=("$f")
done
swiftc -O -target arm64-apple-macos14.0 -swift-version 5 -import-objc-header .build/engine/include/tinyasr.h "${files[@]}" Tests/Screens.swift Tests/Stress.swift "$lib" -o "$dest/Stress-$variant"
"$dest/Stress-$variant" "$PWD/.build/fixture" "${2:-0}" > "$dest/results.tsv"
cut -f1-6 "$dest/results.tsv" | grep -v '^[0-9]'

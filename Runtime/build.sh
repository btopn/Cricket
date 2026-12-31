#!/bin/bash
set -eu
export MACOSX_DEPLOYMENT_TARGET=14.0
python3 Runtime/prepare.py
(cd .build/cricket-engine && RUSTFLAGS="-C target-cpu=apple-m1" cargo build --release --features c-api)
rustc --edition=2024 --crate-type staticlib -O -C panic=abort --extern tinyasr=.build/cricket-engine/target/release/libtinyasr.rlib Runtime/allocator.rs -o .build/libcricket.a

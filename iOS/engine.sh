#!/bin/bash
# Xcode runs this before compiling. It builds the Mac app's speech engine for
# the iPhone or simulator, then copies the speech pack into the app.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
platform=${PLATFORM_NAME:-${1:-iphonesimulator}}
case "$platform" in
  iphoneos) target=aarch64-apple-ios ;;
  iphonesimulator) target=aarch64-apple-ios-sim ;;
  *) echo "error: Unsupported platform $platform" >&2; exit 1 ;;
esac
command -v cargo >/dev/null || { echo "error: Install Rust from https://rustup.rs, then build again." >&2; exit 1; }
# Cargo builds host tools too, so keep Xcode's iPhone settings away from it.
unset SDKROOT LIBRARY_PATH CPATH || true

out=.build/ios/$platform
mkdir -p "$out"
python3 fetch.py
stamp=$(cat Runtime/{build.sh,prepare.py,tinyasr.patch,weights.rs,allocator.rs} runtime.json iOS/engine.sh | shasum -a 256)
if [[ ! -f $out/libcricket.a || $(cat "$out/stamp" 2>/dev/null) != "$stamp" ]]; then
  if command -v rustup >/dev/null; then rustup target add "$target"; fi
  python3 Runtime/prepare.py
  export IPHONEOS_DEPLOYMENT_TARGET=18.0
  # Every iPhone that runs iOS 18 has at least an A12. Faster instructions are
  # detected while the app runs.
  (cd .build/cricket-engine && RUSTFLAGS="-C target-cpu=apple-a12" \
    cargo rustc --release --features c-api --target "$target" --crate-type rlib)
  rustc --edition=2024 --crate-type staticlib -O -C lto=fat -C panic=abort -C target-cpu=apple-a12 --target "$target" \
    --extern tinyasr=".build/cricket-engine/target/$target/release/libtinyasr.rlib" \
    Runtime/allocator.rs -o "$out/libcricket.a"
  echo "$stamp" > "$out/stamp"
fi

if [[ -n ${TARGET_BUILD_DIR:-} ]]; then
  res="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
  mkdir -p "$res"
  cp Sounds/Cricket{Start,Stop}.wav Catalog.json Runtime/NOTICE Silero-LICENSE "$res/"
  cp LICENSE "$res/Cricket-LICENSE"
  cp .build/engine/LICENSE "$res/TinyASR-LICENSE"
  for file in .build/engine/models/*.gz; do
    name=$(basename "$file" .gz)
    if [[ ! -f $res/$name || $file -nt $res/$name ]]; then gzip -dc "$file" > "$res/$name"; fi
  done
fi

#!/bin/bash
# After ./build.sh, run once to prepare the benchmark on Apple Silicon.
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/bench
cp dist/Cricket.app/Contents/Resources/{en-ru-uk.tzf,silero_vad.onnx} .build/
cd .build/bench
export UV_CACHE_DIR="$PWD/cache"
if [ ! -d env ]; then uv venv --python 3.12 env; fi
uv pip install --python env/bin/python pyarrow==27.0.0 soundfile==0.14.0
if [ ! -f test.parquet ]; then
  curl -fLsS --retry 2 https://huggingface.co/datasets/openslr/librispeech_asr/resolve/main/clean/test/0000.parquet -o test.parquet
fi
env/bin/python ../../Benchmark/prepare.py
if [[ ${1:-} = audio-only ]]; then exit 0; fi
(cd ../engine && cargo build --release --features c-api)
for model in tiny base small; do
  if [ ! -f "$model.bin" ]; then
    curl -fLsS --retry 2 "https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-$model.en-q5_1.bin" -o "$model.bin"
  fi
done
shasum -a 256 -c ../../Benchmark/checksums
if [ ! -d whisper.cpp-1.9.6 ]; then
  curl -fsSL --retry 2 https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/refs/tags/v1.9.6 -o whisper.tar.gz
  tar -xzf whisper.tar.gz
fi
cmake -S whisper.cpp-1.9.6 -B release -DCMAKE_BUILD_TYPE=Release -DWHISPER_BUILD_EXAMPLES=OFF -DWHISPER_BUILD_TESTS=OFF -DGGML_CCACHE=OFF -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DBUILD_SHARED_LIBS=ON
cmake --build release --target whisper -j 6

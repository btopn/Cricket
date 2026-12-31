# Cricket speech engine benchmark

[Interactive comparison](comparison.html) · [All configurations](results.csv) · [Per-clip data](clips.csv) · [Repeat runs](repeats.csv)

## Findings on this Mac

Keep TinyASR as the default. The [full-app replay](Cricket.md) covers the subsequent integration. CPU-only Whisper Tiny uses less peak memory than stock TinyASR but produced 15 additional word errors and took longer. Whisper Small reduced the number of errors by 27 relative to TinyASR, with a substantial memory cost.

| Initial run | Peak MiB | Warm idle MiB | Median ms | Errors / 1,298 words |
| --- | ---: | ---: | ---: | ---: |
| TinyASR standalone | 131.6 | 131.6 | 58.4 | 73 |
| TinyASR experimental | 91.4 | 63.7 | 59.0 | 73 |
| Whisper Tiny CPU only | 117.7 | 117.5 | 101.8 | 88 |
| Whisper Base CPU only | 166.5 | 166.3 | 192.2 | 66 |
| Whisper Small CPU only | 378.5 | 378.4 | 575.4 | 46 |
| Whisper Tiny Metal | 215.3 | 145.9 | 39.2 | 88 |
| Whisper Base Metal | 242.2 | 172.3 | 64.1 | 65 |
| Whisper Small Metal | 435.8 | 365.5 | 176.5 | 46 |

Simply turning GPU inference off in a Metal build of Whisper Tiny still yielded 220.3 MiB peak. Removing the backend at build time saved 102.6 MiB in that comparison. In TinyASR, reducing from four threads to one saved about 7 MiB in the mixed harness while increasing median latency from 57.1 to 98.9 ms. Reducing beam width to one produced six extra errors for a similar memory saving.

## What was measured

Apple M4 Pro, 24 GiB unified memory, 12 CPU cores, macOS 27.2.1, AC power. Each configuration ran in a fresh process, one at a time. No microphone, personal recordings, remote speech services, or text rewriting were used. The comparison covers engine processes, including their library and system initialization, rather than the full SwiftUI app. These figures predate the runtime changes in Cricket.

- **Speech.** Two randomly sampled 3–10 second clips per speaker from [LibriSpeech test-clean](https://huggingface.co/datasets/openslr/librispeech_asr), seed 437. The same 80 clips in the same order for every run. 40 readers, 488.095 seconds, 1,298 reference words. Read English in clean conditions. This does not measure noisy or spontaneous dictation, accents across all English regions, or your personal vocabulary.
- **Accuracy.** Corpus word error rate (WER) is the sum of substitutions, insertions and deletions divided by total reference words. Lower is better. Both sides use lowercase letters and digits, apostrophes removed, other punctuation split. Spelled-out numbers and digits remain different. This simple scoring differs from published benchmark normalizers. A few errors can move the ranking. There is no punctuation or capitalization score.
- **Time.** Local wall time from in-memory 16 kHz mono PCM through inference and native text output. Warm median and nearest-rank p95 cover clips 2–80. Startup and the first 8.71-second clip are separate. Speed in multiples of real time uses total warm audio divided by total warm inference time. Capture, WAV conversion, UI, paste, and JSON parsing for scoring are excluded. The first Metal run paid a large one-time setup cost. Startup values are sensitive to OS caches.
- **Memory.** MiB (1,048,576 bytes) from Darwin task_vm_info. Peak is the kernel's ledger_phys_footprint_peak through the loaded idle measurement. Loaded precedes the first transcription. Idle is phys_footprint two seconds after clip 80 with weights retained. Freed is one second after dropping the model, then relief requests allocator pressure relief. Released allocations can remain in the process. These are snapshots, not indefinite idle or memory-pressure tests. Peak resident size is also in the CSV. The footprint better reflects memory charged to the task when using Metal. This is not a measurement of whole-system GPU memory.

## Reading the configurations

- **asr-cpu-4-4** matches Cricket's [TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) settings, English on en-ru-uk, standard voice detector, four threads, beam four, 16,000-sample chunks and the default vocabulary. The last two numbers are thread count and beam width. The harness reproduces the engine calls from Sources/Engine.swift. The mixed benchmark binary links both libraries.
- **asr-stock / asr-pages** are a matched pair of TinyASR-only binaries without Whisper linked. The stock build uses the existing Rust library. The experimental build uses a separate Rust global allocator that requests anonymous, zero-filled pages for allocations at least 64 KiB with compatible alignment, then unmaps them on free. Smaller allocations use the standard allocator. Identical models, same decoding. The app now uses a separate allocator with a 32 KiB threshold and additional changes. Each variant has three process launches including the initial run. The main CSV and chart show the initial run. Check the repeats CSV for variability.
- **tiny / base / small** use [English-only Q5_1 weights](https://huggingface.co/ggerganov/whisper.cpp/tree/5359861c739e955e79d9a303bcbc70fb988958b1) with [whisper.cpp v1.9.6](https://github.com/ggml-org/whisper.cpp/releases/tag/v1.9.6). Four threads, greedy decoding, best of one, no temperature fallback or prior context, no timestamps, flash attention enabled. No external speech detector. Decode policies differ by design to reflect practical deployments.
- **metal** uses the GPU. **cpu** disables GPU inference but links the same Metal-capable build. Logs show that build initialized Metal resources even in CPU mode. **plain** removes Metal at compile time. Use plain when comparing a dedicated CPU-only distribution. Avoid extrapolating from file size alone.

## Reproduce

From the project root on Apple Silicon with Xcode, Rust, CMake, Python 3 and uv installed, use the existing build or run ./build.sh first. Setup downloads the pinned models, source and public dataset. The local benchmark cache occupies about 1.1 GiB. The benchmark does not install a speech model in Cricket.

```sh
bash Benchmark/setup.sh
bash Benchmark/run.sh
bash Benchmark/memory.sh
bash Benchmark/cpu.sh
bash Benchmark/repeat.sh
cd .build/bench
env/bin/python ../../Benchmark/score.py
env/bin/python ../../Benchmark/repeats.py
env/bin/python ../../Benchmark/chart.py
```

The comparison overwrites the generated CSV and HTML results. Test on the same power profile without competing heavy workloads. Native allocator, OS, library version, audio length and the order of the recordings can all change the results. Sustained idle, cancellations, memory pressure and additional Macs need separate validation.

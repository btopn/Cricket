# Cricket on Apple Silicon

[Replay measurements](Cricket-results.txt) · [Runtime changes](../Runtime/tinyasr.patch)

## Results on this Mac

Apple M4 Pro, 24 GB, macOS 27.2.1. The optimized app stayed under 100 MB of physical footprint in this replay, with 3.25 MB of headroom. The average long recording took an extra 0.42 s. The identical transcripts show no accuracy change on this sample.

| Measurement | Stock runtime | Optimized runtime |
| --- | ---: | ---: |
| Warm idle | 168.10 MB | 57.23 MB |
| Peak through first 80 clips | 168.25 MB | 75.25 MB |
| Full replay peak | 363.92 MB | 96.75 MB |
| Peak RSS | 456.03 MB | 220.84 MB |
| Cold first clip | 263.04 ms | 283.33 ms |
| Warm median | 63.29 ms | 68.31 ms |
| Warm 95th percentile | 113.29 ms | 119.37 ms |
| Mean long recording | 4.72 s | 5.14 s |
| Word errors | 73 / 1,298 | 73 / 1,298 |

## What the numbers cover

A release-optimized macOS test process runs Cricket's real App delegate, SwiftUI dashboard, status item, floating panel, sheet views, history and transcription code. Both variants use the same UI and settings. Stock links the unmodified pinned TinyASR library. Final links the same library as the signed Cricket build. This isolates the engine changes. The Swift test entry point substitutes WAV replay for the live microphone, drives the level display, and disables auto-paste, commands and Rewrite. The release app starts model loading when recording begins. Replay deliberately includes model loading in cold latency.

Each fresh process runs 80 unique LibriSpeech test-clean clips from 40 speakers, then repeats them twice with the main window closed. It transcribes a continuous 488.095-second concatenation, handles ten seconds of silence, reopens the window, switches between French/German and English/Russian/Ukrainian six times, opens every Settings section and Recents, then transcribes the long recording again. Recents is capped at 30 entries. The French pack exercises loading with English audio. It is excluded from accuracy and latency scores.

The score uses case-insensitive word edit distance with punctuation stripped, counted once per unique English clip. The script separately compares exact output across the two runs. Matching text doesn't establish accuracy on other languages, microphones, accents or spontaneous speech. Both builds use four workers and beam width four. Warm timings cover 239 calls from submitting the WAV until the app finishes, polled at 1 ms intervals. The main thread also draws UI. Small differences can reflect scheduling.

Memory is reported in decimal MB. Darwin's task_vm_info reports the current physical footprint and a kernel-maintained lifetime peak. A peak shown on a row includes everything up to that point. Idle is sampled after two seconds. Resident size (RSS) includes shared and reclaimable file-backed pages. The packed weights are read-only mappings, so part of the reduction moves memory to reclaimable pages. The OS can evict and read these back, with possible latency under pressure. Other workloads can exceed the observed peak. The test excludes real microphone capture, concurrent downloads, live paste, remote rewriting and forced system memory pressure.

## Reproduction

Use Apple Silicon with Xcode, Rust, Python 3, curl and uv. Run from the project root. The setup downloads public speech data. The stress script obtains the French/German pack and verifies its archive against the bundled catalog. Tests open separate windows and keep test artifacts in .build.

```sh
./build.sh
bash Benchmark/setup.sh audio-only
bash Tests/stress.sh final 2
bash Tests/stress.sh stock 2
python3 Tests/compare.py
bash Tests/preview.sh
python3 Benchmark/report.py
```

Open .build/Cricket.html for the interactive comparison and screen previews. The raw TSV columns are stage, elapsed milliseconds, footprint bytes, peak footprint bytes, resident bytes, peak resident bytes and the latest history entry in Base64. Use matching repeat counts and avoid heavy competing workloads. Re-run on M1 hardware and the oldest target OS before distribution.

## Retention and extended replay

The later Recents build uses a memory-only session by default. In the accelerated [history simulation](history-soak.csv), a separate process inserted 1,000 synthetic entries per simulated day. It opened two pages daily and released them. With seven-day retention the database reached 1,183,744 bytes on day eight and stayed there through day twelve. A complete count found 7,000 entries, then zero after another seven days without writes. The memory column measures the storage test process alone. Text length affects file size.

The [extended replay](soak.txt) repeats the 80 public clips 20 times in one process. It keeps the app window closed for passes 2–20. The measurements are immediately after each group, before two long replays, model switches and UI checks. The first warm idle measurement was 54.82 MB and the last short replay finished at 56.31 MB. Apple’s leaks tool reported zero leaks during replay, with a warning about limited inspection of a restricted process. These results do not establish leak-free operation over 12 days of actual use.

Run from the repository root after the audio setup above.

```sh
bash Tests/retention.sh
bash Tests/history-soak.sh
bash Tests/stress.sh soak 19
python3 Tests/check-soak.py
```

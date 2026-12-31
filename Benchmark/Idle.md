# Cricket and Superwhisper on the same Mac

We sampled both main processes simultaneously on an Apple M4 Pro with 24 GB of unified memory running macOS 27.2.1. Each row below summarizes 120 readings taken at 500 ms intervals using the macOS physical footprint counter (`ri_phys_footprint`). Units are decimal MB. The numbers in parentheses show the observed minimum and maximum.

| Session | Cricket 0.1.0 | Superwhisper 3.9.1 |
| --- | ---: | ---: |
| [Fresh launches](idle-fresh.csv) | **26.0** (26.0–26.1) | **33.1** (33.1–33.1) |
| [Mixed sessions](idle-mixed.csv) | **67.0** (66.9–67.5) | **39.5** (38.8–41.8) |

**Fresh launches** are the comparison used in the README. We launched both installed apps in the background within seconds of each other, waited 30 seconds and then sampled for one minute without dictating. We used the local development build of Cricket from the same app code as the release. An older Cricket process remained open to preserve its session. Its footprint is excluded from the fresh results. The second instance could not claim the original’s global shortcut.

**Mixed sessions** came first. We compared the user's already-running Cricket process after use with a newly launched Superwhisper process. We waited 30 seconds after launching Superwhisper. The sessions were at different stages, so these figures show why launch state matters. They do not compare two warmed engines.

Both measurements cover the main app processes only. They exclude separate helpers and do not measure speech recognition, model quality, GPU allocations in other processes or battery usage. Settings and window states were not standardized. One machine and one sample window cannot establish a general advantage. A matched dictation comparison would require running the same audio through both apps with comparable local models.

## Reproduce

Launch both applications, leave them idle for 30 seconds and identify one PID for each in Activity Monitor. Replace the two placeholders below with those numeric PIDs. The sampler reads process memory counters only.

```sh
mkdir -p .build
clang -O2 Benchmark/idle.c -o .build/idle
.build/idle CRICKET_PID SUPERWHISPER_PID > .build/idle.csv
python3 Benchmark/idle.py .build/idle.csv
```

To check the published medians from the repository root, run `python3 Benchmark/idle.py Benchmark/idle-fresh.csv Benchmark/idle-mixed.csv`.

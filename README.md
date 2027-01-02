<p align="center">
  <img src="docs/images/hero.png" alt="Cricket — private Mac dictation powered by Telegram’s TinyASR" width="100%">
</p>

<p align="center">
  <a href="https://github.com/btopn/Cricket/releases/latest/download/Cricket-macOS-arm64.dmg"><strong>Download Cricket for Mac ↓</strong></a>
  &nbsp; · &nbsp; <a href="#install">Install</a>
  &nbsp; · &nbsp; <a href="GUIDE.md">User guide</a>
  &nbsp; · &nbsp; <a href="Benchmark/Cricket.md">Benchmarks</a>
</p>
<p align="center">
  <a href="https://github.com/btopn/Cricket/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/btopn/Cricket/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <a href="https://github.com/btopn/Cricket/actions/workflows/release.yml"><img alt="Release workflow" src="https://github.com/btopn/Cricket/actions/workflows/release.yml/badge.svg"></a>
  <a href="https://github.com/btopn/Cricket/releases/latest"><img alt="Latest version" src="https://img.shields.io/github/v/release/btopn/Cricket?color=48505c"></a>
  <a href="https://github.com/btopn/Cricket/releases"><img alt="Latest Mac installer downloads" src="https://img.shields.io/github/downloads/btopn/Cricket/latest/Cricket-macOS-arm64.dmg?color=48505c&amp;label=downloads"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-48505c"></a>
</p>

# Cricket · Offline dictation for Mac

Cricket is a **free, open-source Superwhisper alternative** for Apple silicon Macs running macOS 14 or later. [Telegram’s TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) turns speech into text on your Mac, even on the first launch. No account, subscription, telemetry or external transcription server.

![Press Option and Space, say “Meet at eight.” and press the shortcut again to paste those words at the cursor.](docs/images/shortcut.png)

Click in a text field and press <kbd>⌥ Option</kbd> + <kbd>Space</kbd> to start. Press it again to paste with Auto-Paste enabled. Close the main window to keep just the floating dot and menu bar icon.

[Install Cricket](#install) · [Privacy](#what-leaves-your-mac) · [Memory and speed](#memory-and-speed) · [Cricket vs Superwhisper](#cricket-vs-superwhisper)

## How live dictation works

![Cricket showing a two-line preview of a sample dictation and the floating waveform](docs/images/flow.png)

Turn on **Live Preview** to see the latest two lines in Cricket. With Auto-Paste enabled, turn on **Type as You Speak** to stream a draft into a supported text field. Both options start off.

You can start speaking before you pick a field. Click one while recording and Cricket inserts the draft so far. As you keep talking, words and punctuation can change. Moving your cursor or editing the draft stops live updates. [How live typing handles focus and discard](GUIDE.md#type-as-you-speak)

## Language packs and voice commands

![Light mode shows the TinyASR pack library and .tzf import. Dark mode shows a shortcut that expands “quick thanks” to “Thanks for the update!”](docs/images/settings.png)

**Choose a voice model.** English is selected by default. The bundled pack also supports Russian and Ukrainian. Browse 38 [TinyASR packs](MODELS.md), download the ones you need, or import a compatible local `.tzf` file.

**Teach Cricket your vocabulary.** Add names and technical terms. Say “new paragraph” to format a note, or map a phrase like “quick thanks” to “Thanks for the update!”

**Keep the controls small.** Drag the dot anywhere. Hover for Finish and Discard. Choose a persistent waveform, follow the system appearance, or adjust the recording tones.

**Choose what to remember.** Recents defaults to your current session. Set an expiry from one hour to a year, or keep entries indefinitely. [Lock Recents](GUIDE.md#lock-recents) adds local encryption and Touch ID on supported Macs.

## Why TinyASR?

The bundled 38.3 MB speech pack lets you dictate offline. TinyASR works in two passes. The first produces a running draft. When you finish, the second uses the entire recording to resolve words and punctuation. Try saying a sentence with a long pause in the middle and watch how the ending changes.

Cricket uses the [4-bit TinyASR models](https://huggingface.co/TelegramMessenger/TinyASR/tree/main/models) and [Silero VAD](https://github.com/snakers4/silero-vad) for speech detection. It loads one pack at a time and lets macOS reclaim unused model pages. In the same [80-clip English test](Benchmark/Cricket.md), the original and optimized runtimes made **73 word errors each** across 1,298 words.

## What leaves your Mac?

**Your microphone audio stays on your Mac.** Cricket has no analytics SDK, tracking service or account backend. Standard dictation makes no network requests. Audio goes to a temporary file that Cricket deletes after processing or discard. An abrupt exit can leave a temporary file.

Model downloads and Rewrite are optional. The **Buy Me a Coffee** link in Settings opens your browser only when clicked. Your choice of destination app also matters.

- **Model downloads** contact Hugging Face only when you request a pack.
- **Rewrite** is optional and off by default. It sends text to the endpoint you choose. Use a local server to keep rewriting on your Mac.
- **Auto-Paste** replaces your clipboard. Live typing shares provisional text with the destination app, which may save or sync it before you finish. Locking Recents cannot erase those copies.

[Privacy and retention details](GUIDE.md#recents-and-privacy) · [Touch ID verification](GUIDE.md#verify-on-your-mac)

## Memory and speed

| Bundled speech pack | Warm transcription | Peak memory in replay | Extended test |
| :---: | :---: | :---: | :---: |
| **38.3 MB** | **68 ms** | **96.8 MB** | **1,600 dictations** |

On an M4 Pro with 24 GB of memory, Cricket’s [full-app replay](Benchmark/Cricket.md) measured **57 MB** at warm idle, **96.8 MB** peak physical footprint and **68 ms** median warm transcription time on short clips. These measurements used prerecorded speech with Auto-Paste and Rewrite off. Usage varies by workload, model and hardware.

In a separate [1,600-dictation test](Benchmark/soak.txt), memory went from **54.8 MB** after the first 80 clips to **56.3 MB** after the last 80. Peak physical footprint across that extended test, including settings and long recordings, was **93.8 MB**. Actual memory can exceed these measurements.

[View the measurements](Benchmark/Cricket-results.txt) · [Compare TinyASR with English-only Whisper](Benchmark/README.md)

### Cricket vs Superwhisper

![Fresh idle memory on one M4 Pro over 60 seconds. Cricket 0.1.0 used 26.0 MB and Superwhisper 3.9.1 used 33.1 MB.](docs/images/memory.png)

At fresh idle on this Mac, Cricket 0.1.0 used **26.0 MB** and Superwhisper 3.9.1 used **33.1 MB** by median physical footprint. We sampled both main processes together for one minute before dictating. In a separate check, an already-used Cricket session measured 67.0 MB alongside a fresh Superwhisper session at 39.5 MB. Launch state matters.

We haven’t compared both apps during identical dictation sessions. The [raw samples and method](Benchmark/Idle.md) cover idle memory only.

## Install

1. [Download the DMG](https://github.com/btopn/Cricket/releases/latest/download/Cricket-macOS-arm64.dmg) on an **Apple silicon Mac running macOS 14 or later**. Open the disk image, drag **Cricket** into **Applications**, then eject the disk image.
2. Open Cricket and allow **Microphone** access when you start dictating. For automatic insertion, choose **Settings → General → Allow Auto-Paste** and grant Cricket Accessibility access.
3. Click inside a note and try the shortcut. You can change it in **Settings → General**. To dictate without granting Accessibility, turn off Auto-Paste and copy the result from Recents.

Cricket and its disk image are signed with Developer ID and notarized by Apple. Prefer a [ZIP archive](https://github.com/btopn/Cricket/releases/latest/download/Cricket-macOS-arm64.zip)? Unzip it and move Cricket to Applications.

<details>
<summary>Check the DMG against the published SHA-256 checksum</summary>

Download the [checksum file](https://github.com/btopn/Cricket/releases/latest/download/Cricket-macOS-arm64.dmg.sha256) alongside the DMG. From the folder containing both files, run

```sh
shasum -a 256 -c Cricket-macOS-arm64.dmg.sha256
```

The expected result is `Cricket-macOS-arm64.dmg: OK`. This checks the file against the release asset. It does not establish the developer’s identity.

</details>

## Build from source

Use an Apple silicon Mac with Xcode 26 or later, a Rust toolchain supporting edition 2024, Python 3 and curl.

```sh
git clone https://github.com/btopn/Cricket.git
cd Cricket
./build.sh
open dist/Cricket.app
```

The build fetches a pinned runtime and speech pack, verifies each file, then compiles locally. No Apple developer account is required. See the [developer guide](GUIDE.md#development) for signing, tests and profiling.

## Cricket for iPhone

A dictation keyboard with the same offline engine. Build it from source with the [iPhone guide](iOS/README.md).

## Support Cricket

[Report an issue](https://github.com/btopn/Cricket/issues) with your macOS version, chip and steps to reproduce. Please leave out private dictations, recordings and credentials.

<a href="https://buymeacoffee.com/btopn"><img src="https://img.shields.io/badge/Buy_me_a_coffee-FFDD00?style=for-the-badge&amp;logo=buymeacoffee&amp;logoColor=black" alt="Buy me a coffee"></a>

Cricket is [MIT licensed](LICENSE). TinyASR and its models use [Apache 2.0](Runtime/TinyASR-LICENSE) with [local modifications](Runtime/NOTICE). [Silero VAD](Silero-LICENSE) uses MIT.

<p align="center">
  <img src="docs/images/hero.png" alt="Cricket — offline dictation for Apple silicon Macs running macOS 14 or newer" width="100%">
</p>

<p align="center">
  <a href="https://github.com/btopn/Cricket/releases/latest/download/Cricket-macOS-arm64.zip"><strong>Download Cricket for Mac ↓</strong></a>
  &nbsp; · &nbsp; <a href="#install">Install</a>
  &nbsp; · &nbsp; <a href="GUIDE.md">User guide</a>
  &nbsp; · &nbsp; <a href="Benchmark/Cricket.md">Benchmarks</a>
</p>
<p align="center">
  <a href="https://github.com/btopn/Cricket/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/btopn/Cricket/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <a href="https://github.com/btopn/Cricket/actions/workflows/release.yml"><img alt="Release workflow" src="https://github.com/btopn/Cricket/actions/workflows/release.yml/badge.svg"></a>
  <a href="https://github.com/btopn/Cricket/releases/latest"><img alt="Latest version" src="https://img.shields.io/github/v/release/btopn/Cricket?color=48505c"></a>
  <a href="https://github.com/btopn/Cricket/releases"><img alt="Mac ZIP downloads" src="https://img.shields.io/github/downloads/btopn/Cricket/Cricket-macOS-arm64.zip/total?color=48505c"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-48505c"></a>
</p>

# Cricket

Press <kbd>⌥ Option</kbd> + <kbd>Space</kbd>, speak, then press it again. Cricket transcribes on your Mac and pastes the result where you were typing. Close the window and keep just a tiny floating dot and a menu bar icon.

**No account. No telemetry.** The first speech model is included. You can dictate with Wi-Fi off from the first launch.

## Install

1. [Download the ZIP](https://github.com/btopn/Cricket/releases/latest/download/Cricket-macOS-arm64.zip) on an **Apple silicon Mac running macOS 14 or later**. Unzip it and drag Cricket to Applications.
2. Open Cricket and allow **Microphone** access when you start dictating. For automatic insertion, choose **Settings → General → Allow Auto-Paste** and grant Cricket Accessibility access.
3. Click inside a note and try the shortcut. You can change it in **Settings → General**. To dictate without granting Accessibility, turn off Auto-Paste and copy the result from Recents.

> [!IMPORTANT]
> The downloadable build is ad hoc signed and has not been notarized by Apple. macOS may block it on first launch. If you trust the download, review the warning in **System Settings → Privacy & Security**. You can also [build from source](#build-from-source).

<details>
<summary>Check the ZIP against the published SHA-256 checksum</summary>

Download the [checksum file](https://github.com/btopn/Cricket/releases/latest/download/Cricket-macOS-arm64.zip.sha256) alongside the ZIP. From the folder containing both files, run

```sh
shasum -a 256 -c Cricket-macOS-arm64.zip.sha256
```

The expected result is `Cricket-macOS-arm64.zip: OK`. This checks the file against the release asset. It does not establish the developer’s identity.

</details>

## See the words arrive

![Cricket showing a two-line preview of a sample dictation and the floating waveform](docs/images/flow.png)

Turn on **Live Preview** to see the latest two lines in Cricket. With Auto-Paste enabled, turn on **Type as You Speak** to stream a draft into a supported text field. Both options start off.

You can start speaking before you pick a field. Click one while recording and Cricket inserts the draft so far. As you keep talking, words and punctuation can change. Moving your cursor or editing the draft stops live updates. [How live typing handles focus and discard](GUIDE.md#type-as-you-speak)

## Make it yours

<img align="right" src="docs/images/models.png" alt="Cricket’s searchable TinyASR model library and local import button" width="39%">

**Choose a voice model.** English is selected by default. The bundled pack also supports Russian and Ukrainian. Browse 38 [TinyASR packs](MODELS.md), download the ones you need, or import a compatible local `.tzf` file.

**Teach Cricket your vocabulary.** Add names and technical terms. Say “new paragraph” to format a note, or map a phrase like “quick thanks” to a reply you use often.

**Keep the controls small.** Drag the dot anywhere. Hover for Finish and Discard. Choose a persistent waveform, follow the system appearance, or adjust the recording tones.

**Choose what to remember.** Recents defaults to your current session. Set an expiry from one hour to a year, or keep entries indefinitely. [Lock Recents](GUIDE.md#lock-recents) adds local encryption and Touch ID on supported Macs.

<br clear="right">

## What leaves your Mac?

Cricket transcribes audio locally using [TinyASR](https://huggingface.co/TelegramMessenger/TinyASR). Audio is recorded to a temporary file and deleted after processing or discard. An abrupt exit can leave a temporary file.

- **Model downloads** contact Hugging Face only when you request a pack.
- **Rewrite** is optional and off by default. It sends text to the endpoint you choose. Use a local server to keep rewriting on your Mac.
- **Auto-Paste** replaces your clipboard. Live typing shares provisional text with the destination app, which may save or sync it before you finish. Locking Recents cannot erase those copies.

[Privacy and retention details](GUIDE.md#recents-and-privacy) · [Touch ID verification](GUIDE.md#verify-on-your-mac)

## Memory and speed

On an M4 Pro with 24 GB of memory, Cricket’s [full-app replay](Benchmark/Cricket.md) measured **57 MB** at warm idle, **97 MB** peak physical footprint and **68 ms** median warm transcription time on short clips. These measurements used prerecorded speech with Auto-Paste and Rewrite off. Usage varies by workload, model and hardware.

[View the measurements](Benchmark/Cricket-results.txt) · [Compare TinyASR with English-only Whisper](Benchmark/README.md)

## Build from source

Use an Apple silicon Mac with Xcode 26 or later, a Rust toolchain supporting edition 2024, Python 3 and curl.

```sh
git clone https://github.com/btopn/Cricket.git
cd Cricket
./build.sh
open dist/Cricket.app
```

The build fetches a pinned runtime and speech pack, verifies each file, then compiles locally. No Apple developer account is required. See the [developer guide](GUIDE.md#development) for signing, tests and profiling.

## Support Cricket

[Report an issue](https://github.com/btopn/Cricket/issues) with your macOS version, chip and steps to reproduce. Please leave out private dictations, recordings and credentials.

<a href="https://buymeacoffee.com/btopn"><img src="https://img.shields.io/badge/Buy_me_a_coffee-FFDD00?style=for-the-badge&amp;logo=buymeacoffee&amp;logoColor=black" alt="Buy me a coffee"></a>

Cricket is [MIT licensed](LICENSE). TinyASR and its models use [Apache 2.0](Runtime/TinyASR-LICENSE) with [local modifications](Runtime/NOTICE). [Silero VAD](Silero-LICENSE) uses MIT.

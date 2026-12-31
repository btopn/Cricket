# Speech models in Cricket

Cricket ships one speech pack and one speech engine. The [TinyASR release](https://huggingface.co/TelegramMessenger/TinyASR/tree/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models) has 38 speech packs. Shipping every archive would add up to 1.35 GB of compressed downloads. Cricket starts with the English, Russian and Ukrainian pack and downloads additional packs only on request.

## Choosing English

The default is English. The [TinyASR C API](https://github.com/dkaraush/tinyasr/blob/c2e03f26442ab2e4b9e14c3919a85eede2f86d84/include/tinyasr.h) takes one language per recognition. Choosing English selects the English decoder path even when the pack supports several languages. This release has no English-only pack.

For a future English-only option, the first candidate to test is [Whisper tiny.en](https://huggingface.co/openai/whisper-tiny.en) using whisper.cpp. An English-only label alone cannot predict performance on your voice. Compare identical recordings including names, commands, pauses, and background noise. Measure word errors, punctuation corrections, time from stop to paste, peak memory, and added download size. Keep TinyASR as the default until the comparison is useful.

## What the files mean

Hugging Face hosts repositories. Each engine defines its own expected files and preprocessing.

| Family | Published artifacts | Cricket support |
| --- | --- | --- |
| [Telegram TinyASR](https://huggingface.co/TelegramMessenger/TinyASR) | INT4 speech packs in gzip archives, plus separate training checkpoints. Cricket bundles Silero VAD for speech detection. | Download .tzf.gz from the built-in catalog or import an uncompressed .tzf. |
| [OpenAI Whisper tiny.en](https://huggingface.co/openai/whisper-tiny.en/tree/main) | Safetensors weights, tokenizer and processing configuration | Requires a Whisper runtime and matching configuration. |
| [Whisper.cpp](https://huggingface.co/ggerganov/whisper.cpp) | Converted GGML .bin models. The listed tiny.en Q5_1 is 31 MiB and base.en Q5_1 is 57 MiB. | Possible second engine. Its decoder and language handling would need separate integration. |
| [Parakeet for Core ML](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml/tree/main) | Multiple compiled .mlmodelc directories for components such as the encoder and decoder | Requires a compatible collection of components, vocabulary, and decoding code. |

Only TinyASR files are selectable today. Renaming files cannot convert between engines.

## Download and storage

- The checked-in [catalog](Catalog.json) uses [Hugging Face file metadata](https://huggingface.co/api/models/TelegramMessenger/TinyASR/tree/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models) and language choices from the [upstream demo](https://github.com/dkaraush/tinyasr/blob/c2e03f26442ab2e4b9e14c3919a85eede2f86d84/web/index.html). It also includes the English/Persian pack, checked against the native runtime. The demo favors the bundled pack for English. Some packs include additional language codes internally.
- Browsing and searching are offline. Download uses a [pinned revision](https://huggingface.co/docs/huggingface_hub/guides/download) over HTTPS. The installer checks archive length and SHA-256, decompresses to a staging file, loads it with TinyASR, checks the advertised language codes and moves the validated file into place.
- Downloads live under `~/Library/Application Support/Cricket/Models/`. Switch to another model before removing a downloaded pack. Imported files stay where you selected them. Cricket stores their path. The app never deletes externally imported files.
- Sizes use decimal MB. The bundled pack is 33,400,935 bytes compressed and 38,257,705 bytes installed. The shared voice activity detector adds 2,204,103 bytes. The picker shows the compressed size before download and reads the model file size from disk after installation. Temporary space for both files is needed during installation. Memory use is separate.
- To update the catalog, pin the new model revision in Sources/Models.swift, refresh the metadata and language codes together, and verify compatibility with the pinned engine. Run `bash Tests/models.sh` after building for a live download check in a temporary directory. This test makes network requests and checks two additional packs.

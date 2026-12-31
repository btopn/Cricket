# Cricket user and developer guide

Native macOS dictation with [Telegram TinyASR](https://huggingface.co/TelegramMessenger/TinyASR). The local build is in `dist/Cricket.app`. Requires Apple Silicon and macOS 14 or later. The Swift app targets arm64 and the Rust engine targets the M1 instruction set. Tested locally on an M4 Pro.

## Privacy

Cricket requires no account and collects no telemetry. There is no analytics switch because there is no analytics service. Ordinary dictation works offline from the first launch. The model catalog is included in the app.

Two optional features use a network connection. The **Buy Me a Coffee** button beside Done in Settings opens the support page in your browser only when clicked. Downloading a pack contacts Hugging Face. Enabling Rewrite sends the transcript, expanded shortcuts and instructions to your configured service. Leave Rewrite off for local dictation, or use a local model server you trust. Cricket never uploads microphone audio.

## First use

1. Open Cricket and choose Start dictation to grant Microphone access. Stop and open Recents to see your first transcript.
2. In **Settings → General**, turn on Auto-Paste and select **Allow Auto-Paste**. Approve Cricket in macOS Privacy & Security. Cricket checks permission to send keystrokes when you return and shows **Auto-Paste allowed**. If you switched signing identities and macOS still lists an older Cricket, remove the stale entry and add the current `dist/Cricket.app`.
3. Focus a text field in another app. Press Option + Space, speak after the short rising tone, then press the shortcut again. A lower tone confirms recording has stopped. In **Settings → General → Recording Sounds**, adjust the volume or turn both tones off. Releasing the slider previews the start sound while idle. To change the saved global shortcut, click **Settings → General → Start & Stop Dictation** and hold one or two modifiers (Option, Control, Shift or Command) together with one other key. Release all keys to save. Esc cancels. A Shift-only combination can override typing that capital letter globally. If the shortcut is unavailable, the previous one stays in place. Hover over the floating control and click the trash can to discard. Closing the window removes the Dock icon while leaving the menu bar and floating control active. Choose Open Cricket from the Cricket menu bar icon to restore the window and Dock icon. Quit with Command-Q.

Auto-paste replaces the clipboard. If Accessibility is denied, use Command-V. If the active app changes or auto-paste is off, copy from Recents. The focus check tracks the app only, so keep the same text field selected. An app can ignore synthetic keystrokes. Temporary WAVs are deleted after decoding or cancellation. An abrupt exit can leave a temporary file.

## Live Preview

Turn on **Settings → General → Live Preview** before dictating to see the latest two lines in the main window. It defaults to off. Keep Cricket visible and start with your shortcut while the destination field has focus. The preview runs locally and may revise words and punctuation. It shares the recording and loaded model with the final pass and uses additional processing while enabled.

New words fade and settle into place unless Reduce Motion is enabled. By default, only the final transcript is delivered. Drafts never go to the clipboard, Recents or Rewrite.

### Type as You Speak

With Live Preview and Auto-Paste on, enable **Type as You Speak** in General to share provisional text with a supported editor. This is off by default. Start with the cursor in a text field, or begin speaking first. If Cricket shows **Click a text field**, click inside a supported editor during recording without selecting text. Cricket inserts the full draft so far and continues typing there, even if you started in another app. Once attached, Cricket will not transfer the draft to a second field. Look for **Typing live** in Cricket. Codex and ChatGPT use targeted keyboard events for draft edits and macOS Accessibility for selection and verification. Cricket waits for the editor to acknowledge changes. Other supported editors use Accessibility for both operations. If an editor ignores the first draft, Cricket can still paste the final transcript after verifying the original field, contents and insertion point. If live editing is unavailable from the outset, Cricket uses **Paste on finish**.

Cricket checks the focused field, its text and cursor position before revising its own draft. It temporarily holds the surrounding text in memory for comparison. Moving the cursor, switching fields or editing the draft can interrupt live typing. When interrupted, check the editor for leftover text and get the final transcript from Recents. Finish applies commands and optional Rewrite to the full transcription and updates the draft in place. Discard attempts to remove the draft while it can still verify the field. The receiving app can store, sync or act on drafts immediately, even if you discard later.

Run `bash Tests/typing.sh` with Accessibility permission to verify ignored writes, paste eligibility, revisions, rollback and caret changes between two disposable local processes.

## Floating Control

Click the dot or bars to start or finish. Hover to reveal controls. Drag the middle of the control to reposition it. Right-click to choose a mode. Cricket remembers the position and mode.

- **Dot** stays small until hovered. The center pulses red while recording.
- **Auto** is the default for new installations. It opens the waveform during recording and returns to a dot when processing finishes.
- **Waveform** keeps an 80 × 24 point capsule visible. The bars reflect recent microphone levels. Hover expands it to 124 × 32 points.

The final voice levels fold into a moving figure eight during transcription and Rewrite. The main window and floating control share the same animation clock. Short results can be pasted while the animation settles. Starting a new dictation immediately interrupts that motion. With Reduce Motion enabled the indicator is static.

## Recents and privacy

Open Recents from the clock icon or menu bar. Unlock Recents if prompted, then choose a period under **Keep dictations**. If the change requires deletion, review the selected period and confirm or cancel in the same sheet. Cricket keeps only its own dictations and never reads clipboard history.

- **Until I quit** is the default. Cricket holds up to 30 recent texts in memory and never writes these entries to the history database. Closing the window leaves the app running. Quit with Command-Q or Quit Cricket to end the session. A fresh launch cannot restore these entries, even after a forced quit.
- **1 hour, 1 day, 7 days, 30 days, 90 days or 1 year** retain text and creation time locally. Durations run from creation, with 24 hours per day and 365 days per year. Cricket schedules deletion at expiry and checks again at launch, wake, activation and before displaying history. If the Mac is asleep or Cricket is closed at expiry, cleanup runs when Cricket resumes or launches.
- **Indefinitely** keeps entries until you clear them or switch to a shorter period. Disk use grows with the amount of text saved. Only the visible page of up to 30 entries loads into the UI. Use Older and Newer to navigate.

Switching from memory-only to saved history clears the current session after confirmation. Only new dictations are saved. Switching back deletes all saved entries. Shortening the period removes older entries immediately. Expanding it cannot restore deleted text. Clear all removes history without changing retention.

### Lock Recents

**Lock Recents is off by default.** Turn it on in Recents and complete Touch ID to encrypt existing and future transcript text on this Mac. If setup fails, the previous setting remains in effect. A Mac without enrolled Touch ID cannot enable or unlock this protection.

**Before changing your fingerprints**, turn off Lock Recents while Touch ID still works. Adding or removing even one fingerprint invalidates the key under [Apple’s current biometric set policy](https://developer.apple.com/documentation/security/secaccesscontrolcreateflags/biometrycurrentset). Any fingerprint already enrolled for your account can authorize access. There is no password fallback or recovery key. Erasing the Mac, losing access to Touch ID or moving the database to another Mac can make history permanently unreadable.

**Upgrading from older builds** — If you see **Upgrade to Touch ID**, the existing lock still permits Mac password authentication. Quit older copies of Cricket before upgrading. The upgrade requires a working Touch ID sensor and replaces the reading key, re-encrypting every saved entry in one database transaction. Cancelling or failing the upgrade keeps the older lock intact. This build keeps those entries hidden until you finish the upgrade. Older backups retain their original protection.

#### What the lock covers

- [HistoryLock.swift](Sources/HistoryLock.swift) uses Apple CryptoKit HPKE to encrypt each transcript with Curve25519 and ChaChaPoly. Cricket can add entries using the public key while locked. The reading key is encrypted with P‑256 HPKE and AES‑GCM for a device-bound Secure Enclave key. The private key requires `biometryCurrentSet` for use. Cricket never receives your fingerprint.
- [Recents.swift](Sources/Recents.swift) uses a fresh authentication context for each unlock and for turning encryption off. Turning it off converts history to plaintext. Clicking Lock, closing Recents, switching apps or sleeping the Mac clears the displayed entries and releases the reading key.
- This protects locked transcript text at rest. It cannot guarantee secrecy on a compromised Mac or while history is open. Dates, counts, approximate lengths and retention settings remain visible. Pasted text, clipboard contents, temporary audio, external Rewrite services and earlier backups are separate. **Until I quit** keeps session entries out of the history database.

#### Verify on your Mac

Run these commands from the project folder. [The tests](Tests/HistoryProtection.swift) use disposable keys and temporary records. They do not open your history.

```sh
bash Tests/protection.sh
VERIFY_TOUCH_ID=1 bash Tests/protection.sh
```

The first run checks that a hardware key denies noninteractive access. Look for “Secure Enclave denied noninteractive access”. A skipped hardware check provides no hardware verification. The automated storage tests use temporary software keys to check encrypted writes, upgrades, rollback, rejection of the old reading key and relaunch while locked. The second run also requests Touch ID to decrypt a test message with a disposable Secure Enclave key. Neither test constitutes an independent security audit.

Saved history is a local SQLite database at `~/Library/Application Support/Cricket/History/Recents.sqlite` with owner-only file permissions. By default transcripts are plaintext. SQLite secure deletion is enabled and empty pages are reclaimed automatically. The setting itself can remain in an empty database. These controls cover Cricket’s history. They cannot erase pasted text, the system clipboard, external rewrite service data, filesystem snapshots, OS swap or backups. Temporary audio is handled separately as described above.

## Personalize

- **Settings → General → Appearance** offers Dark (default), Light and System. The floating control stays black in all three. The clock and sliders beside Close open Recents and Settings. The main window has a fixed size.
- **Floating Control** shows Dot, Auto and Waveform side by side for idle and recording. The animated previews use simulated levels and never start the microphone.
- **Custom Vocabulary** in Rewrite works even when rewriting is off and gives the recognizer spelling hints for unusual names or words. Separate them with commas. This field starts empty. Clear it to disable hints. Use personal shortcuts in Commands for exact substitutions.

- **Commands** supports inline English formatting and whole-utterance shortcuts. Try saying “my signature” by itself. Disable commands when dictating literal phrases like “new line”.
- **Models** defaults to English. Click the model name in the lower left to search 38 packs, download a pack and select Use. Choose its language from the menu. Import a local .tzf file to use your own TinyASR pack. See [model formats and storage](MODELS.md). Set spelling hints in Rewrite → Custom Vocabulary.
- **Rewrite** is off by default. Enter a full OpenAI-compatible chat completions URL and model ID. The preset points to a local Ollama server, which must be running with the selected model installed. For a remote service use HTTPS. Only enable this for a trusted endpoint. It receives the prompt and transcript including expanded shortcuts. The optional bearer key lasts until quit. Settings including endpoint, vocabulary, rules and prompt persist in UserDefaults. Keep secrets out of these fields.

## Development

Run `./build.sh` with Xcode 26 or later, Rust (edition 2024), Python 3 and curl. The first build fetches only the files listed in runtime.json from the pinned [TinyASR runtime](https://github.com/dkaraush/tinyasr) and verifies their Git blob IDs. For consistent permissions across builds, set `SIGN_IDENTITY` or save the SHA-1 identity from `security find-identity -v -p codesigning` in the ignored local file `.build/sign-identity`. The environment takes priority. Without either, builds use an ad hoc signature and may require fresh permission after each rebuild.

Edit [Cricket.icon](Cricket.icon) in Icon Composer. The build compiles the layered Mac icon and its compatibility fallback using actool. Icon.swift renders the same SVG layers as a template for the menu bar and window headers.

Run `bash Tests/test.sh` after building for synthesized speech, command expansion and loopback rewrite tests. Run `bash Tests/lifecycle.sh` to test Command-V insertion in a disposable field using a private pasteboard, window behavior, the floating panel and memory peaks during copy feedback and picker presentation in a separate test process. Set `CHECK_SETTINGS=1` to click through the Appearance menu and test the sound switch and two audible volume previews. Set `CAPTURE_GLASS=1` to capture the dashboard and settings in both themes on macOS 14.4 or later. Run `bash Tests/preview.sh` to render the dashboard, each Settings section and both Recents states. Test microphone capture, shortcut registration and auto-paste interactively with a blank document.

Run `bash Tests/import.sh` to test the same import handler used by the file picker. It loads a temporary copy of the bundled .tzf, checks language selection, rejects invalid files, compares a synthesized transcript with the bundled model and verifies the saved selection in a second process. If the French/German fixture is installed, the test also switches between packs. No network access or microphone is needed.

Run `bash Tests/protection.sh` for encrypted storage, conversion rollback and locked access tests. Successful test unlocks use a temporary software key. The hardware check denies access without authentication. Run `bash Tests/retention-menu.sh` to exercise all eight retention choices, confirmation, cancellation and reopening with a disposable encrypted history. Run `bash Tests/retention.sh` to test policy changes, expiry, normal and forced exit, and relaunch with temporary fixtures. Run `bash Tests/history-soak.sh` to simulate 12 days of saved history. For the full 1,600-clip replay, run `bash Benchmark/setup.sh audio-only` then `bash Tests/stress.sh soak 19`.

## Memory and performance

See the [full-app replay](Benchmark/Cricket.md) for memory, latency and transcript comparisons. The separate [engine comparison](Benchmark/README.md) covers Whisper and the original allocator experiment.

The build applies the changes in `Runtime/` to a separate copy of the verified sources. Large Rust allocations use anonymous pages that are unmapped on release. During model loading, Cricket packs immutable weights into a private temporary file, unlinks it immediately after opening, and maps the packed regions read-only. These pages can be reclaimed and read back from storage. This trades some load time and temporary disk use for a smaller footprint. If the backing store is unavailable, the engine falls back to heap storage and may exceed the measured memory budget. Audio and transcripts never go into that file.

Cricket loads a single model at a time and begins loading when recording starts. The encoder processes overlapping convolution tiles and reuses packed attention values at the original precision. Context, beam width, model and language settings stay intact.

TinyASR and its model are Apache 2.0. Silero VAD is MIT. Licenses and the upstream README are bundled in Contents/Resources.

To test Live Preview with the existing benchmark fixtures, run `python3 Tests/fixtures.py` after preparing the benchmark, then `CHECK_LIVE=1 bash Tests/lifecycle.sh`. This replays speech into a growing WAV, checks draft updates and cancellation, and compares the final text with preview disabled.

### Publishing a Mac release

A version tag runs the Release workflow and produces a tested, ad hoc CI artifact. A successful workflow means the artifact is ready for signing. Only the signing Mac publishes the download.

1. Install a [Developer ID Application certificate](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) with its private key in the login keychain. Set `APPLE_TEAM_ID` to the distribution team ID.
2. Once per signing Mac, run `xcrun notarytool store-credentials Cricket --team-id "$APPLE_TEAM_ID" --apple-id "$APPLE_ID"` with your Apple Account email in `APPLE_ID`. Enter an app-specific password at the secure prompt. Set `NOTARY_PROFILE` to reuse a different Keychain profile.
3. Increment both versions in Info.plist, commit and push the matching v-prefixed tag. From a clean checkout of that tag, run `bash Runtime/release.sh RUN_ID` using the successful Release workflow run ID within seven days.

The script checks the tag, commit, workflow and ZIP checksum before signing. It enables the hardened runtime with microphone input, requests a secure timestamp, submits to Apple, and staples the accepted ticket to the app. It extracts the final ZIP and checks the team, signature, entitlements, ticket and Gatekeeper assessment before building the drag-to-Applications disk image. The installer uses an isolated Python environment with pinned dependencies and a Swift-rendered Retina background. The script checks the mounted app and Applications link, then signs, notarizes and staples the DMG separately. It publishes both formats with SHA-256 checksums. The submission record stays under the ignored `.build` directory. Keep private keys and Apple credentials off GitHub.

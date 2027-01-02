# Cricket for iPhone

Dictate in any app from a keyboard, with the same offline speech engine as [Cricket for Mac](../README.md). Requires iOS 18 or later.

## Put it on your iPhone

You need a Mac with Xcode 26 or later, [Rust](https://rustup.rs) and an Apple account.

1. Create `iOS/Config/Local.xcconfig` with your own team and a name nobody else uses. Git ignores this file.

   ```
   DEVELOPMENT_TEAM = ABCDE12345
   CRICKET_ID = com.yourname.cricket
   ```

2. Open `iOS/Cricket.xcodeproj`, choose your iPhone at the top and press Run. The first build downloads the speech pack and compiles the engine.
3. Follow the three steps Cricket shows on first launch. They allow the microphone, add the keyboard and try it out.

Cricket needs an App Group so the keyboard and app can talk. Xcode creates it when you press Run.

## How the keyboard works

iOS doesn’t let a keyboard use the microphone. Cricket splits the job in two. The app listens and turns speech into text. The keyboard shows your words above the keys and types them.

The first time you tap the black button, Cricket opens and starts listening. Swipe right along the bottom edge to go back, or tap the app name in the top left corner. iOS gives apps no way to do that swipe for you. After that, **Keep Mic Ready** holds the microphone open for 5 minutes, so your next dictations start without leaving the app you’re in. Change the time, or turn it off, in Settings.

While the microphone is ready, iOS shows its orange dot. Cricket drops that sound immediately and only records between your start and finish.

## What matches the Mac

| Mac | iPhone |
| --- | --- |
| Global shortcut | Keyboard button, Action button, Control Center, Lock Screen, Siri, Back Tap |
| Floating control with Dot, Auto and Waveform | The same black control above the keys, plus the Dynamic Island |
| Auto-Paste | Auto-Insert. It types into the field and leaves your clipboard alone |
| Live Preview, off by default | Live Preview, on by default |
| Type as You Speak | Type as You Speak |
| Touch ID lock for Recents | Face ID or Touch ID lock |
| Keep dictations until you quit | Until Cricket closes. iOS can close background apps at any time |
| Rewrite with Ollama on this Mac | Rewrite with Ollama on a Mac on your network, or any HTTPS service |
| Language packs, imports, commands, shortcuts, vocabulary, sounds, appearance | The same |

The keyboard also has Undo, accented letters, a space bar that moves the cursor, and number pads. It has one English layout and no autocorrect. Dictation works in every language pack.

## Privacy

- Speech becomes text on your iPhone. Audio sits in a temporary file until it’s transcribed or discarded.
- **Allow Full Access** lets the keyboard reach the Cricket app. The keyboard has no network code and doesn’t save what you type.
- A finished dictation waits up to 2 minutes in storage shared by the app and keyboard, then expires. With Lock Recents on, only dictations you start from the keyboard go there.
- The Dynamic Island shows that Cricket is listening. It never shows your words.

## Before the App Store

- Apple’s [guideline 4.4.1](https://developer.apple.com/app-store/review/guidelines/) says keyboards must not launch other apps. Opening Cricket from its own keyboard is a gray area that other dictation keyboards also rely on.
- The coffee link may need to become an in-app purchase.

## Tests

```sh
bash iOS/Tests/logic.sh      # live typing and recording files
bash iOS/Tests/simulator.sh  # the whole app and keyboard, with screenshots in .build/shots
```

The simulator test speaks from a file because build machines have no microphone. GitHub runs it on an iPhone 17 Pro and an iPhone SE. Check the microphone, haptics and Face ID on an iPhone.

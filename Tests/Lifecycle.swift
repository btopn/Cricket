import AVFoundation
import ScreenCaptureKit
import SwiftUI

@main struct Lifecycle {
  @MainActor static func main() {
    let app = NSApplication.shared
    for name in ["CricketStart", "CricketStop"] {
      let cue = NSSound(named: NSSound.Name(name))!
      precondition(cue.duration > 0 && cue.duration < 0.1)
      cue.volume = 0
      precondition(cue.play())
      print(name, cue.duration)
    }
    UserDefaults.standard.removeObject(forKey: "vocabulary")
    let delegate = App()
    precondition(delegate.vocabulary.isEmpty)
    let enabled = delegate.recordingSounds
    let volume = delegate.cueVolume
    delegate.recordingSounds = false
    delegate.cueVolume = 0.35
    delegate.playCue(starting: true)
    precondition(!UserDefaults.standard.bool(forKey: "recordingSounds"))
    precondition(UserDefaults.standard.double(forKey: "cueVolume") == 0.35)
    delegate.recordingSounds = true
    precondition(delegate.cueVolume == 0.35)
    delegate.recordingSounds = enabled
    delegate.cueVolume = volume
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
      guard let window = app.windows.first(where: { $0.title == "Cricket" }),
        let panel = app.windows.compactMap({ $0 as? FloatingPanel }).first
      else {
        print("Missing window")
        exit(1)
      }
      let screen = NSRect(x: -1200, y: 40, width: 1200, height: 800)
      let size = NSSize(width: 124, height: 32)
      precondition(
        screen.contains(FloatingPanel.placement(center: .zero, size: size, screen: screen)))
      Task { @MainActor in
        print(
          "Shortcut", delegate.shortcut.label, delegate.shortcutReady,
          "Screen maximum", panel.screen?.maximumFramesPerSecond ?? 0)
        @MainActor func key(
          _ code: UInt16, _ flags: NSEvent.ModifierFlags, _ text: String,
          type: NSEvent.EventType = .keyDown
        )
          -> NSEvent
        {
          NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: flags, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: text,
            charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
        }
        await checkPaste(window)
        if ProcessInfo.processInfo.environment["CHECK_LIVE"] != nil {
          do {
            try await checkLive(delegate, window: window)
            exit(0)
          } catch {
            print("Live Preview failed", error)
            exit(1)
          }
        }
        if ProcessInfo.processInfo.environment["CHECK_SETTINGS"] != nil {
          await checkSettings(delegate, window: window)
          await pause()
        }
        if #available(macOS 14.4, *), ProcessInfo.processInfo.environment["CAPTURE_GLASS"] != nil {
          let originalTheme = delegate.theme
          defer { delegate.theme = originalTheme }
          app.activate(ignoringOtherApps: true)
          for theme in [App.Theme.dark, .light] {
            delegate.theme = theme
            delegate.mode = .auto
            for page in [nil, Panel.general, .models, .recents, .commands, .rewrite, nil] {
              let listening = page == nil && delegate.mode == .waveform
              if listening {
                delegate.samples = (0..<25).map { $0.isMultiple(of: 4) ? 1.0 : 0.5 }
              }
              delegate.recording = listening
              delegate.panel = page
              await pause()
              if page == .general {
                delegate.cueVolume = 0.6
                await pause()
              }
              let target = window.attachedSheet ?? window
              do {
                let own = try await SCShareableContent.currentProcess
                if let item = own.windows.first(where: { $0.windowID == target.windowNumber }) {
                  let filter = SCContentFilter(desktopIndependentWindow: item)
                  let config = SCStreamConfiguration()
                  config.showsCursor = false
                  config.ignoreShadowsSingleWindow = true
                  config.width = Int(target.frame.width * target.backingScaleFactor)
                  config.height = Int(target.frame.height * target.backingScaleFactor)
                  let shot = try await SCScreenshotManager.captureImage(
                    contentFilter: filter, configuration: config)
                  let file = URL(
                    fileURLWithPath: (theme == .dark
                      ? ".build/glass-"
                      : ".build/light-")
                      + (page?.rawValue ?? (listening ? "recording" : "home")) + ".png")
                  try NSBitmapImageRep(cgImage: shot).representation(using: .png, properties: [:])!
                    .write(to: file)
                } else {
                  print("Missing test window", target.windowNumber)
                }
              } catch { print(error) }
              delegate.cueVolume = volume
              delegate.panel = nil
              delegate.recording = false
              if page == .rewrite { delegate.mode = .waveform }
              await pause()
            }
          }
        }
        print("Window", window.frame.size, window.styleMask, window.minSize, window.maxSize)
        for x in [45, 74] {
          let point = NSPoint(x: x, y: Int(window.frame.height) - 16)
          let target = window.contentView?.superview?.hitTest(point)
          precondition(target is NSHostingView<Dashboard>)
        }
        precondition(window.minSize == window.maxSize && window.minSize == window.frame.size)
        precondition(!window.styleMask.contains(.resizable))
        precondition(window.frame.size == NSSize(width: 420, height: 244))
        precondition(window.standardWindowButton(.miniaturizeButton)?.isHidden != false)
        precondition(window.standardWindowButton(.zoomButton)?.isHidden != false)
        let original = delegate.shortcut
        delegate.toggleShortcutCapture()
        app.postEvent(key(40, [], "k"), atStart: false)
        app.postEvent(key(40, [], "k", type: .keyUp), atStart: false)
        try? await Task.sleep(for: .milliseconds(80))
        precondition(delegate.capturingShortcut && delegate.shortcutMessage != nil)
        app.postEvent(key(53, [], ""), atStart: true)
        try? await Task.sleep(for: .milliseconds(80))
        precondition(!delegate.capturingShortcut && delegate.shortcut == original)
        delegate.toggleShortcutCapture()
        delegate.updateModifiers([.shift])
        precondition(DictationShortcut.symbols(delegate.heldModifiers) == ["⇧"])
        delegate.capture(key(6, [.shift], "z"))
        delegate.updateModifiers([])
        precondition(delegate.pendingShortcut?.keys == ["⇧", "Z"] && delegate.shortcut == original)
        delegate.cancelShortcutCapture()
        precondition(delegate.pendingShortcut == nil && DictationShortcut.saved() == original)
        delegate.toggleShortcutCapture()
        delegate.capture(key(40, [.control, .shift, .option], "k"))
        delegate.release(40)
        delegate.updateModifiers([])
        precondition(delegate.shortcut == original && delegate.capturingShortcut)
        delegate.capture(key(40, [.control], "k"))
        delegate.updateModifiers([.control, .option])
        precondition(delegate.pendingShortcut?.keys == ["⌃", "⌥", "K"])
        delegate.updateModifiers([])
        precondition(delegate.shortcut == original)
        delegate.release(40)
        precondition(
          delegate.shortcut.keys == ["⌃", "⌥", "K"]
            && delegate.shortcut == DictationShortcut.saved())
        delegate.toggleShortcutCapture()
        delegate.capture(key(49, [.option], " "))
        precondition(delegate.pendingShortcut == .standard && delegate.shortcut.name == "K")
        delegate.release(49)
        precondition(delegate.capturingShortcut)
        delegate.updateModifiers([])
        if delegate.capturingShortcut {
          // The user's running Cricket can already own Option-Space.
          precondition(delegate.shortcutMessage != nil && delegate.shortcut.name == "K")
          delegate.cancelShortcutCapture()
        } else {
          precondition(delegate.shortcut == .standard && delegate.shortcutReady)
        }
        UserDefaults.standard.removeObject(forKey: DictationShortcut.preference)
        delegate.mode = .dot
        await pause()
        precondition(panel.frame.width == 18)
        capture("dot")
        delegate.recording = true
        await pause()
        capture("dot-recording")
        delegate.recording = false
        delegate.mode = .auto
        delegate.busy = true
        var widths: [CGFloat] = []
        for _ in 0..<34 {
          panel.refresh(animated: true)
          widths.append(panel.frame.width)
          try? await Task.sleep(for: .milliseconds(12))
        }
        print("Expansion", widths)
        precondition(panel.frame.width == 80 && (widths.max() ?? 0) <= 86)
        delegate.recording = true
        delegate.busy = false
        delegate.samples = (0..<25).map { 0.54 + 0.39 * sin(Double($0) * 1.22) }
        delegate.elapsed = 12
        await pause()
        precondition(panel.frame.width == 80)
        func pause() async { try? await Task.sleep(for: .milliseconds(420)) }
        @MainActor func capture(_ name: String, main: Bool = false) {
          let view = (main ? window : panel).contentView!
          view.layoutSubtreeIfNeeded()
          let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
          view.cacheDisplay(in: view.bounds, to: bitmap)
          if name.hasPrefix("dot") {
            let center = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)!
              .usingColorSpace(.sRGB)!
            let red = center.redComponent - center.greenComponent > 0.3
            precondition(red == (name == "dot-recording"))
            precondition(bitmap.colorAt(x: 0, y: 0)!.alphaComponent < 0.1)
            precondition(
              bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)!.alphaComponent
                > 0.5)
          }
          try! bitmap.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: ".build/" + name + ".png"))
        }
        await pause()
        precondition(panel.frame.width == 80)
        capture("wave")
        panel.hover(true)
        await pause()
        precondition(panel.frame.width == 124)
        capture("hover")
        @MainActor func drag(x: CGFloat, delta: CGFloat) {
          let before = panel.frame
          for (type, localX) in [
            (NSEvent.EventType.leftMouseDown, x), (.leftMouseDragged, x + delta), (.leftMouseUp, x),
          ] {
            let event = NSEvent.mouseEvent(
              with: type, location: NSPoint(x: localX, y: 16),
              modifierFlags: [], timestamp: CACurrentMediaTime(), windowNumber: panel.windowNumber,
              context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            panel.sendEvent(event)
          }
          panel.hover(true)
          precondition(panel.frame.midX == before.midX + delta && delegate.recording)
        }
        drag(x: 17, delta: 24)
        drag(x: 107, delta: -24)
        drag(x: 62, delta: 24)
        drag(x: 62, delta: -24)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
          delegate.recording = false
          delegate.animateDiscard()
          precondition(delegate.discardPhase == .collecting)
          let begin = CACurrentMediaTime()
          if ProcessInfo.processInfo.environment["CAPTURE_BIN"] != nil {
            for i in 0..<27 {
              let delay = Double(i) / 30 - (CACurrentMediaTime() - begin)
              try? await Task.sleep(for: .seconds(max(0.001, delay)))
              capture("motion/bin-\(i)")
            }
          }
          try? await Task.sleep(for: .seconds(SignalView.discardDuration + 0.30))
          precondition(delegate.discardPhase == .idle)
          delegate.recording = true
          await pause()
        }
        panel.hover(false)
        await pause()
        precondition(panel.frame.width == 80)
        capture("Listening", main: true)
        if ProcessInfo.processInfo.environment["CAPTURE_MOTION"] != nil {
          let start = CACurrentMediaTime()
          for i in 0..<108 {
            let delay = start + Double(i) / 30 - CACurrentMediaTime()
            try? await Task.sleep(for: .seconds(max(0.003, delay)))
            if i < 36 && i % 3 == 0 {
              delegate.samples =
                Array(delegate.samples.dropFirst()) + [0.48 + 0.4 * sin(Double(i) * 0.43)]
            }
            if i == 36 {
              delegate.recording = false
              delegate.beginProcessing()
            }
            if i == 92 { delegate.endProcessing() }
            capture("motion/main-\(i)", main: true)
            capture("motion/pill-\(i)")
          }
          exit(0)
        }
        delegate.recording = false
        delegate.beginProcessing()
        try? await Task.sleep(for: .milliseconds(150))
        capture("Folding", main: true)
        capture("pill-fold")
        await pause()
        capture("Processing", main: true)
        capture("pill-loop")
        precondition(panel.frame.width == 80)
        delegate.endProcessing()
        await pause()
        precondition(panel.frame.width == 18)
        delegate.mode = .waveform
        await pause()
        delegate.beginProcessing()
        try? await Task.sleep(for: .milliseconds(35))
        delegate.endProcessing()
        precondition(!delegate.busy && delegate.processingSince != nil)
        try? await Task.sleep(for: .milliseconds(500))
        precondition(delegate.processingSince == nil && panel.frame.width == 80)
        delegate.mode = .dot
        await pause()
        window.performClose(nil)
        await pause()
        print("Closed", app.activationPolicy().rawValue, window.isVisible, panel.isVisible)
        guard app.activationPolicy() == .accessory, !window.isVisible, panel.isVisible else {
          exit(2)
        }
        delegate.show()
        await pause()
        print("Reopened", app.activationPolicy().rawValue, window.isVisible, panel.isVisible)
        guard app.activationPolicy() == .regular, window.isVisible, panel.isVisible else { exit(3) }
        await checkFeedback(in: window)
        exit(0)
      }
    }
    withExtendedLifetime(delegate) { app.run() }
  }
}

extension Lifecycle {
  // Exercise the controls in the fixed 554-point General sheet, including the
  // actual dropdown selection and slider release, in the isolated test app.
  @MainActor static func checkSettings(_ model: App, window: NSWindow) async {
    let previous = (model.theme, model.cueVolume, model.recordingSounds)
    defer {
      model.panel = nil
      (model.theme, model.cueVolume, model.recordingSounds) = previous
    }
    NSApp.activate()
    model.theme = .dark
    model.cueVolume = 0.25
    model.recordingSounds = true
    model.panel = .general
    func pause(_ ms: Int = 380) async { try? await Task.sleep(for: .milliseconds(ms)) }
    await pause(700)
    let sheet = window.attachedSheet!
    let initialPeak = peak()
    @MainActor func input(_ x: CGFloat, _ y: CGFloat, end: CGFloat? = nil) {
      let events: [NSEvent.EventType] =
        end == nil
        ? [.leftMouseDown, .leftMouseUp] : [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
      for type in events {
        let e = NSEvent.mouseEvent(
          with: type,
          location: NSPoint(x: type == .leftMouseDown ? x : end ?? x, y: sheet.frame.height - y),
          modifierFlags: [], timestamp: CACurrentMediaTime(), windowNumber: sheet.windowNumber,
          context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        NSApp.postEvent(e, atStart: false)
      }
    }
    for (expected, y) in [(App.Theme.light, 324.0), (.dark, 292.0), (.system, 356.0)] {
      input(480, 248)
      await pause()
      input(481, y)
      await pause()
      print(
        "Chose", expected, "result", model.theme, "sheet", sheet.effectiveAppearance.name, "home",
        window.effectiveAppearance.name)
      precondition(model.theme == expected)
      let appearance = (expected.appearance ?? NSApp.effectiveAppearance).bestMatch(from: [
        .aqua, .darkAqua,
      ])
      do {
        precondition(
          sheet.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == appearance
            && window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == appearance)
      }
      precondition(UserDefaults.standard.string(forKey: "theme") == expected.rawValue)
    }
    let themePeak = peak()
    input(493, 294)
    await pause()
    print("Sounds", model.recordingSounds)
    precondition(!model.recordingSounds)
    input(493, 294)
    await pause()
    let cue = NSSound(named: "CricketStart")!
    for end in [310.0, 330.0] {
      input(295 + model.cueVolume * 102, 294, end: end)
      for _ in 0..<50 {
        if cue.isPlaying { break }
        await pause(5)
      }
      precondition(cue.isPlaying && abs(Double(cue.volume) - model.cueVolume) < 0.001)
      let target = end == 310 ? 0.14 : 0.35
      precondition(abs(target - model.cueVolume) < 0.06)
      print("Slider", model.cueVolume, "sound", cue.volume, "playing", cue.isPlaying)
      await pause()
    }
    print("Settings peak MB before / appearance / sound", initialPeak, themePeak, peak())
    precondition(
      peak() - initialPeak < 50, "Large graphics allocation during appearance or sound changes")
  }
}

// Exercise the real shortcut through the local Edit menu without global permissions.
private final class PasteFixture: NSTextView {
  let board = NSPasteboard.withUniqueName()
  var calls = 0
  override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    if menuItem.action == #selector(paste(_:)) { return true }
    return super.validateMenuItem(menuItem)
  }
  override func paste(_ sender: Any?) {
    calls += 1
    precondition(readSelection(from: board))
  }
}

extension Lifecycle {
  @MainActor static func checkPaste(_ window: NSWindow) async {
    let field = PasteFixture(frame: CGRect(x: 0, y: 0, width: 310, height: 32))
    defer {
      window.makeFirstResponder(nil)
      field.removeFromSuperview()
      field.board.releaseGlobally()
    }
    let text = "Cricket · dictation test"
    precondition(field.board.setString(text, forType: .string))
    window.contentView!.addSubview(field)
    precondition(window.makeFirstResponder(field))
    var events = [NSEvent]()
    precondition(App.sendPaste { events.append(NSEvent(cgEvent: $0)!) })
    precondition(events.map(\.type) == [.keyDown, .keyUp])
    for event in events {
      precondition(event.keyCode == 9 && event.modifierFlags.contains(.command))
    }
    // Keep delivery local even when another app has focus during the test.
    let edit = NSApp.mainMenu!.items.compactMap(\.submenu).first { $0.title == "Edit" }!
    let paste = edit.item(withTitle: "Paste")!
    paste.target = field
    defer { paste.target = nil }
    guard edit.performKeyEquivalent(with: events[0]), field.calls == 1, field.string == text else {
      print("Failed to insert fixture", field.calls)
      exit(1)
    }
    print("Auto-Paste passed · one insertion from private clipboard via Edit menu")
  }
}

extension Lifecycle {
  @MainActor static func checkLive(_ app: App, window: NSWindow) async throws {
    let url = URL(fileURLWithPath: ".build/live-fixture.wav")
    defer { try? FileManager.default.removeItem(at: url) }
    let defaults = UserDefaults.standard
    defaults.removeObject(forKey: "livePreview")
    guard !App().livePreview else { throw Failure("Preview should default off") }
    app.pack = ""
    app.language = "en"
    app.vocabulary = ""
    app.livePreview = true
    defer { app.livePreview = false }
    guard App().livePreview else { throw Failure("Preview setting not saved") }
    let source = try AVAudioFile(
      forReading: URL(fileURLWithPath: ".build/fixture/4970-29093-0012.wav"))
    let baseline = try await app.engine.recognize(
      source.url, pack: "", language: "en", vocabulary: "")
    let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: 3200)!
    var writer: AVAudioFile? = try AVAudioFile(
      forWriting: url, settings: source.fileFormat.settings)
    let revision = NSPasteboard.general.changeCount
    app.recording = true
    app.startPreview(url)
    var drafts = Set<String>()
    while source.framePosition < source.length {
      try source.read(into: buffer)
      try writer!.write(from: buffer)
      app.elapsed = Int(source.framePosition / 16000)
      app.samples = (0..<25).map { 0.5 + 0.3 * sin(Double($0)) }
      try await Task.sleep(for: .milliseconds(150))
      if !app.draft.isEmpty && drafts.insert(app.draft).inserted {
        print("Draft", Double(source.framePosition) / 16000, app.draft)
      }
    }
    guard drafts.count >= 2, app.recents.entries.isEmpty,
      NSPasteboard.general.changeCount == revision
    else {
      throw Failure("Missing updates or premature delivery")
    }
    if #available(macOS 14.4, *) {
      let own = try await SCShareableContent.currentProcess
      if let item = own.windows.first(where: { $0.windowID == window.windowNumber }) {
        let config = SCStreamConfiguration()
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.width = 840
        config.height = 488
        let shot = try await SCScreenshotManager.captureImage(
          contentFilter: SCContentFilter(desktopIndependentWindow: item), configuration: config)
        try NSBitmapImageRep(cgImage: shot).representation(using: .png, properties: [:])!.write(
          to: URL(fileURLWithPath: ".build/live-preview.png"))
      }
    }
    app.stopPreview()
    app.recording = false
    writer = nil
    let final = try await app.engine.recognize(url, pack: "", language: "en", vocabulary: "")
    guard app.draft.isEmpty, final == baseline else { throw Failure("Transcription changed") }
    app.recording = true
    app.startPreview(url)
    try await Task.sleep(for: .milliseconds(400))
    app.livePreview = false
    app.startPreview(url)
    try await Task.sleep(for: .milliseconds(600))
    guard app.draft.isEmpty else { throw Failure("Stale draft") }
    print("Preview passed", drafts.count, "updates, identical final transcript, peak MB", peak())
  }
}

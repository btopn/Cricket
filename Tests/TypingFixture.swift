import AppKit

// Simulate an editor that reports AXSelectedText as writable, then ignores it.
private final class TestEditor: NSTextView {
  override func setAccessibilitySelectedText(_ text: String?) {
    if text != "Ignored draft" { super.setAccessibilitySelectedText(text) }
  }
}

@main struct TypingFixture {
  @MainActor static func main() {
    if CommandLine.arguments.count == 4 {
      Task { @MainActor in
        await runChild()
        exit(0)
      }
      RunLoop.main.run()
      return
    }
    runParent()
  }
  @MainActor static func runChild() async {

    let pid = pid_t(CommandLine.arguments[1])!
    print(
      "Fixture active", NSRunningApplication(processIdentifier: pid)?.isActive as Any, "trusted",
      AXIsProcessTrusted(), "match",
      NSRunningApplication(processIdentifier: pid)?.executableURL?.standardizedFileURL
        == Bundle.main.executableURL?.standardizedFileURL)
    guard let target = NSRunningApplication(processIdentifier: pid),
      target.executableURL?.standardizedFileURL == Bundle.main.executableURL?.standardizedFileURL,
      target.isActive, AXIsProcessTrusted()
    else {
      print("Test window inactive or permission unavailable")
      exit(2)
    }
    let point = CGPoint(x: Double(CommandLine.arguments[2])!, y: Double(CommandLine.arguments[3])!)
    let backlog = String(repeating: "This is an example of an earlier sentence. 👋 ", count: 48)
    let cricket = App()
    cricket.livePreview = true
    cricket.liveTyping = false
    cricket.paste = true
    cricket.recording = true
    cricket.receiveDraft("Disabled")
    cricket.checkClickedField(at: point, in: target)
    try? await Task.sleep(for: .milliseconds(100))
    guard cricket.typingHint.isEmpty else { exit(13) }
    cricket.liveTyping = true
    cricket.checkClickedField(at: point, in: target)
    cricket.stopPreview()
    try? await Task.sleep(for: .milliseconds(100))
    guard cricket.typingHint.isEmpty else { exit(14) }
    cricket.receiveDraft(backlog)
    guard cricket.draft.count == 240,
      LiveTyping(target, clickedAt: .init(x: -9999, y: -9999)) == nil
    else { exit(9) }
    cricket.checkClickedField(at: point, in: target)
    try? await Task.sleep(for: .milliseconds(450))
    guard cricket.typingHint == "Typing live" else {
      print("No late target")
      exit(10)
    }
    cricket.receiveDraft(backlog + "More words")
    try? await Task.sleep(for: .milliseconds(180))
    guard cricket.typingHint == "Typing live" else { exit(11) }
    cricket.receiveDraft("")
    try? await Task.sleep(for: .milliseconds(180))
    cricket.stopPreview()
    cricket.recording = false
    print("Late click caught up and continued streaming")
    guard let keyboard = LiveTyping(target, useKeyboard: true),
      await keyboard.updateDraft(backlog), await keyboard.updateDraft(backlog + "More words"),
      await keyboard.replace(with: "")
    else {
      print("Unicode keyboard catch-up failed")
      exit(12)
    }
    print("Verified long Unicode input and rollback")
    guard let rejected = LiveTyping(target), await !rejected.replace(with: "Ignored draft"),
      rejected.stopped, rejected.canFallback, await rejected.preparePaste(), rejected.readyToPaste
    else {
      print("Rejected edit failed to qualify for Auto-Paste")
      exit(8)
    }
    print("Ignored first draft permits final paste at unchanged cursor")
    guard let typing = LiveTyping(target) else {
      print("No writable fixture")
      exit(3)
    }
    for text in ["I am", "I am here", "I’m here 👋", "I’m here 👋!", ""] {
      guard await typing.replace(with: text) else {
        print("Failed revision", text)
        exit(4)
      }
      try? await Task.sleep(for: .milliseconds(120))
    }
    guard await typing.replace(with: "Final.") else { exit(5) }
    print("Draft, emoji, revision and rollback passed")
    try? await Task.sleep(for: .milliseconds(500))
    guard await !typing.replace(with: "Must never appear"), typing.stopped, !typing.canFallback,
      await !typing.preparePaste()
    else { exit(6) }
  }
  @MainActor static func runParent() {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    var sawBacklog = false
    var sawContinuation = false
    let expected =
      "Before " + String(repeating: "This is an example of an earlier sentence. 👋 ", count: 48)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 410, height: 100), styleMask: [.titled],
      backing: .buffered, defer: false)
    let field = TestEditor(frame: window.contentView!.bounds)
    field.isRichText = false
    field.string = "Before  after"
    window.title = "Cricket · Disposable typing test"
    window.contentView = field
    window.center()
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(field)
    field.setSelectedRange(NSRange(location: 7, length: 0))
    app.activate(ignoringOtherApps: true)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
      let child = Process()
      child.executableURL = Bundle.main.executableURL!
      let center = window.convertPoint(
        toScreen: NSPoint(x: field.bounds.midX, y: field.bounds.midY))
      child.arguments = [
        String(getpid()), String(Double(center.x)),
        String(Double(NSScreen.screens[0].frame.maxY - center.y)),
      ]
      child.terminationHandler = { child in
        DispatchQueue.main.async {
          print("Fixture length", field.string.utf16.count)
          guard child.terminationStatus == 0 else { exit(child.terminationStatus) }
          guard sawBacklog, sawContinuation, field.string == "Before Final. after" else { exit(7) }
          print("Caret change stopped delivery")
          exit(0)
        }
      }
      try! child.run()
      Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { timer in
        if field.string == expected + " after" { sawBacklog = true }
        if sawBacklog && field.string == expected + "More words after" { sawContinuation = true }
        if field.string == "Before Final. after" {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            field.setSelectedRange(NSRange(location: 0, length: 0))
          }
          timer.invalidate()
        }
      }
    }
    app.run()
  }
}

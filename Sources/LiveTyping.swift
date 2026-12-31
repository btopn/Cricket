import AppKit
import ApplicationServices

// Only touch a collapsed insertion point in the original focused editor.
// All offsets passed to Accessibility use UTF-16, including for emoji.
@MainActor final class LiveTyping {
  private let app: NSRunningApplication
  private let owner: AXUIElement
  private let field: AXUIElement
  private let anchor: Int
  private let usesKeyboard: Bool
  private let before: String
  private let after: String
  private var inserted = ""
  private(set) var stopped = false
  private(set) var attempted = false
  private var ending = false

  func finishStreaming() { ending = true }

  private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
      return nil
    }
    return value
  }

  private static func focused(_ owner: AXUIElement) -> AXUIElement? {
    guard let value = attribute(owner, kAXFocusedUIElementAttribute),
      CFGetTypeID(value) == AXUIElementGetTypeID()
    else { return nil }
    return (value as! AXUIElement)
  }

  private static func selection(_ field: AXUIElement) -> CFRange? {
    guard let value = attribute(field, kAXSelectedTextRangeAttribute),
      CFGetTypeID(value) == AXValueGetTypeID()
    else { return nil }
    var range = CFRange()
    guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
    return range
  }

  private static func permitted(_ field: AXUIElement) -> Bool {
    guard let role = attribute(field, kAXRoleAttribute) as? String,
      [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole].contains(role),
      attribute(field, kAXSubroleAttribute) as? String != kAXSecureTextFieldSubrole,
      attribute(field, "AXProtectedContent") as? Bool != true
    else { return false }
    return true
  }

  private static func contains(_ field: AXUIElement, point: CGPoint) -> Bool {
    guard let origin = attribute(field, kAXPositionAttribute),
      let size = attribute(field, kAXSizeAttribute),
      CFGetTypeID(origin) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
    else { return false }
    var frame = CGRect.zero
    guard AXValueGetValue(origin as! AXValue, .cgPoint, &frame.origin),
      AXValueGetValue(size as! AXValue, .cgSize, &frame.size)
    else { return false }
    return frame.contains(point)
  }

  init?(_ app: NSRunningApplication, clickedAt point: CGPoint? = nil, useKeyboard: Bool? = nil) {
    guard app.isActive, app.processIdentifier != getpid(), AXIsProcessTrusted() else { return nil }
    let owner = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(owner, 0.12)
    guard let field = Self.focused(owner) else { return nil }
    AXUIElementSetMessagingTimeout(field, 0.12)
    if let point, !Self.contains(field, point: point) { return nil }
    guard Self.permitted(field), let selection = Self.selection(field), selection.length == 0,
      selection.location >= 0
    else { return nil }
    // Codex advertises writable AXSelectedText but silently ignores assignments.
    // AXSelectedTextRange does work, including for replacing a provisional tail.
    let keyboard =
      useKeyboard ?? ["com.openai.codex", "com.openai.chat"].contains(app.bundleIdentifier ?? "")
    for key in [kAXSelectedTextAttribute, kAXSelectedTextRangeAttribute] {
      if keyboard && key == kAXSelectedTextAttribute { continue }
      var writable = DarwinBoolean(false)
      guard AXUIElementIsAttributeSettable(field, key as CFString, &writable) == .success,
        writable.boolValue
      else { return nil }
    }
    guard let text = Self.attribute(field, kAXValueAttribute) as? String,
      text.utf16.count <= 65536, selection.location <= text.utf16.count,
      let split = Range(NSRange(location: selection.location, length: 0), in: text)
    else { return nil }
    self.app = app
    usesKeyboard = keyboard
    self.owner = owner
    self.field = field
    anchor = selection.location
    before = String(text[..<split.lowerBound])
    // The empty contenteditable exposes a synthetic line break which disappears
    // after the first keystroke. Preserve real line breaks in nonempty fields.
    after = keyboard && text == "\n" && anchor == 0 ? "" : String(text[split.upperBound...])
  }

  private func focused() -> Bool {
    guard app.isActive, !app.isTerminated, let current = Self.focused(owner),
      CFEqual(current, field), Self.permitted(field)
    else { return false }
    return true
  }

  private func matches(_ text: String, _ location: Int, _ length: Int) -> Bool {
    guard focused(), let range = Self.selection(field),
      range.location == location, range.length == length,
      let value = Self.attribute(field, kAXValueAttribute) as? String
    else { return false }
    let expected = before + text + after
    return value.utf16.elementsEqual(expected.utf16)
      || (usesKeyboard && expected.isEmpty && value == "\n")
  }

  // Web editors update their Accessibility snapshots asynchronously. Poll for
  // acknowledgement without blocking the main thread or repeating a write.
  private func confirmed(_ text: String, _ location: Int, _ length: Int) async -> Bool {
    if matches(text, location, length) { return true }
    for _ in 0..<16 {
      guard app.isActive else { return false }
      do { try await Task.sleep(for: .milliseconds(25)) } catch { return false }
      if matches(text, location, length) { return true }
    }
    return false
  }

  private func selectTail(from start: Int) async -> Bool {
    let end = anchor + inserted.utf16.count
    guard matches(inserted, end, 0) else { return false }
    if start == end { return true }
    var range = CFRange(location: start, length: end - start)
    guard let selection = AXValueCreate(.cfRange, &range),
      AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, selection)
        == .success
    else { return false }
    return await confirmed(inserted, start, end - start)
  }

  // A full paste is safe only at the original, unchanged insertion point or
  // over a verified selection containing exactly Cricket's own draft.
  func preparePaste() async -> Bool {
    if stopped && !inserted.isEmpty { return false }
    return await selectTail(from: anchor)
  }

  var readyToPaste: Bool { matches(inserted, anchor, inserted.utf16.count) }
  var canFallback: Bool { inserted.isEmpty && readyToPaste }

  private func type(_ suffix: String) -> Bool {
    guard CGPreflightPostEventAccess() else { return false }
    // Never synthesize Return or Tab in a chat composer. Multiline commands
    // and long replacements are delivered through the final paste path.
    let code: CGKeyCode = suffix.isEmpty ? 51 : 0
    guard let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
      let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false)
    else { return false }
    let units = Array(suffix.utf16)
    for event in [down, up] {
      event.flags = []
      if !units.isEmpty {
        event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
      }
      event.postToPid(app.processIdentifier)
    }
    return true
  }

  func updateDraft(_ draft: String) async -> Bool {
    // Keep Return out of chat composers. The final paste restores paragraphs.
    let text =
      usesKeyboard ? draft.components(separatedBy: .newlines).joined(separator: " ") : draft
    return await replace(with: text, streaming: true)
  }

  @discardableResult func replace(with text: String, streaming: Bool = false) async -> Bool {
    let end = anchor + inserted.utf16.count
    guard !stopped, matches(inserted, end, 0) else {
      stopped = true
      return false
    }
    if text.utf16.elementsEqual(inserted.utf16) { return true }
    var prefix = 0
    for (old, new) in zip(inserted, text) {
      guard String(old).utf16.elementsEqual(String(new).utf16) else { break }
      prefix += String(old).utf16.count
    }
    let suffix = (text as NSString).substring(from: prefix)
    if usesKeyboard
      && ((!streaming && suffix.utf16.count > 255)
        || suffix.rangeOfCharacter(from: .controlCharacters) != nil)
    {
      return false
    }
    let start = anchor + prefix
    guard await selectTail(from: start), matches(inserted, start, end - start) else {
      stopped = true
      return false
    }
    // A minute of speech exceeds a single Unicode keyboard event. Split only
    // at character boundaries and verify each insertion before sending more.
    var remaining = suffix[...]
    var expected = (text as NSString).substring(to: prefix)
    repeat {
      var chunk = remaining
      if usesKeyboard && remaining.utf16.count > 200 {
        var units = 0
        chunk = remaining.prefix { character in
          units += character.utf16.count
          return units <= 200
        }
        guard !chunk.isEmpty else { return false }
      }
      attempted = true
      let sent =
        usesKeyboard
        ? type(String(chunk))
        : AXUIElementSetAttributeValue(
          field, kAXSelectedTextAttribute as CFString, String(chunk) as CFString) == .success
      expected += chunk
      guard sent, await confirmed(expected, anchor + expected.utf16.count, 0) else {
        stopped = true
        return false
      }
      inserted = expected
      remaining = remaining[chunk.endIndex...]
      if streaming && ending && !remaining.isEmpty { return false }
    } while !remaining.isEmpty
    return true
  }
}

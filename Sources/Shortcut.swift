import Carbon.HIToolbox
import SwiftUI

struct DictationShortcut: Codable, Equatable {
  let key: UInt32
  let modifiers: UInt32
  let name: String

  static let standard = Self(key: UInt32(kVK_Space), modifiers: UInt32(optionKey), name: "Space")
  static let preference = "dictationShortcut"
  static func saved(in defaults: UserDefaults = .standard) -> Self {
    guard let data = defaults.data(forKey: preference),
      let saved = try? JSONDecoder().decode(Self.self, from: data)
    else { return .standard }
    return saved
  }

  static func symbols(_ modifiers: UInt32) -> [String] {
    let flags = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
    return flags.compactMap { modifiers & UInt32($0.0) != 0 ? $0.1 : nil }
  }

  var keys: [String] { Self.symbols(modifiers) + [name] }
  var label: String { modifiers == 0 ? name : Self.symbols(modifiers).joined() + " " + name }

  static func modifiers(for flags: NSEvent.ModifierFlags) -> UInt32 {
    var mods: UInt32 = 0
    if flags.contains(.control) { mods |= UInt32(controlKey) }
    if flags.contains(.option) { mods |= UInt32(optionKey) }
    if flags.contains(.shift) { mods |= UInt32(shiftKey) }
    if flags.contains(.command) { mods |= UInt32(cmdKey) }
    return mods
  }

  static func read(_ event: NSEvent) -> Self? {
    let mods = modifiers(for: event.modifierFlags)
    let code = Int(event.keyCode)
    let functions = [
      kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
      kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
    let fn = functions.firstIndex(of: code)
    let special = [
      kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab", kVK_Delete: "Delete",
      kVK_ForwardDelete: "⌦", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑",
      kVK_DownArrow: "↓", kVK_Home: "Home", kVK_End: "End", kVK_PageUp: "Page Up",
      kVK_PageDown: "Page Down",
      kVK_ANSI_KeypadEnter: "Enter", kVK_Escape: "Esc",
    ]
    let name =
      fn.map { "F\($0+1)" } ?? special[code] ?? event.charactersIgnoringModifiers?.uppercased()
      ?? ""
    guard !name.isEmpty else {
      return nil
    }
    return Self(key: UInt32(code), modifiers: mods, name: name)
  }

  func register() -> EventHotKeyRef? {
    var ref: EventHotKeyRef?
    let result = RegisterEventHotKey(
      key, modifiers, EventHotKeyID(signature: 0x4352_4B54, id: 1),
      GetApplicationEventTarget(), 0, &ref)
    return result == noErr ? ref : nil
  }
}

struct ShortcutRecorder: View {
  @ObservedObject var app: App
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      let title = Label("Start & Stop Dictation", systemImage: "keyboard").font(.headline)
      Button {
        app.toggleShortcutCapture()
      } label: {
        HStack {
          title
          Spacer()
          let keys = app.pendingShortcut?.keys ?? DictationShortcut.symbols(app.heldModifiers)
          HStack(spacing: 5) {
            if !app.capturingShortcut {
              Text(app.shortcut.label)
            } else if keys.isEmpty {
              Text("Press keys…")
            } else {
              ForEach(keys.indices, id: \.self) { i in
                if i > 0 { Image(systemName: "plus").font(.system(size: 9)).opacity(0.55) }
                Text(keys[i])
              }
            }
          }.font(.callout.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 13).frame(height: 30).controlSurface()
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).disabled(app.busy || app.recording)
        .help(app.capturingShortcut ? "Click to cancel" : "Click to change the dictation shortcut")
      if let message = app.shortcutMessage {
        Text(message).font(.caption).foregroundStyle(.secondary)
      } else if !app.capturingShortcut && !app.shortcutReady {
        Text("Shortcut unavailable. Click to choose another.").font(.caption).foregroundStyle(
          .secondary)
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSText.didBeginEditingNotification)) { _ in
      if app.capturingShortcut { app.cancelShortcutCapture() }
    }
    .onDisappear { app.cancelShortcutCapture() }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification))
    { _ in
      app.cancelShortcutCapture()
    }
  }
}

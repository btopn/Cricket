import AppKit
import CryptoKit

// Exercise the real sheet with a disposable database and a test-only software key.
@main struct RetentionMenuTest {
  @MainActor static func main() {
    let app = NSApplication.shared
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let file = root.appendingPathComponent("Recents.sqlite")
    let model = App(historyURL: file)
    app.delegate = model
    app.setActivationPolicy(.regular)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
      Task { @MainActor in
        do {
          defer { try? FileManager.default.removeItem(at: root) }
          try await exercise(model, file: file)
        } catch {
          print("Retention test failed", error)
          exit(1)
        }
        exit(0)
      }
    }
    withExtendedLifetime(model) { app.run() }
  }

  @MainActor static func exercise(_ model: App, file: URL) async throws {
    NSApp.activate(ignoringOtherApps: true)
    model.panel = .recents
    try await Task.sleep(for: .milliseconds(600))
    let sheet = NSApp.windows.first { $0.title == "Cricket" }!.attachedSheet!
    let key = P256.KeyAgreement.PrivateKey()
    let envelope = try HistoryLock(device: Data(), publicKey: key.publicKey)
    let reader = try envelope.unwrap(key)
    let store = model.recents
    try store.apply(.enable, envelope: envelope, key: reader)
    precondition(store.add("Temporary test entry"))
    store.lock()
    try store.apply(.unlock, envelope: envelope, key: reader)
    try await Task.sleep(for: .milliseconds(350))

    @MainActor func click(_ x: CGFloat, _ y: CGFloat) async throws {
      for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(
          with: type, location: NSPoint(x: x, y: y),
          modifierFlags: [], timestamp: CACurrentMediaTime(), windowNumber: sheet.windowNumber,
          context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        NSApp.postEvent(event, atStart: false)
      }
      try await Task.sleep(for: .milliseconds(430))
      guard NSApp.isActive, !store.locked else {
        throw Failure("The test window lost focus or locked. Keep it in front while testing.")
      }
    }

    @MainActor func select(_ policy: Retention) async throws {
      try await click(479, 35)
      let index = Retention.allCases.firstIndex(of: policy)!
      try await click(440, 79 + CGFloat(Retention.allCases.count - 1 - index) * 32)
    }

    try await select(.quarter)
    try await click(342, 48)  // Cancel
    precondition(store.policy == .session && store.entries.count == 1)
    try await select(.quarter)
    precondition(store.policy == .session && store.entries.count == 1)
    try await click(458, 48)  // Change and delete
    precondition(store.policy == .quarter && store.entries.isEmpty)
    for policy in Retention.allCases {
      try await select(policy)
      precondition(store.policy == policy && store.protected && !store.locked)
      let reopened = Recents(url: file)
      precondition(reopened.policy == policy && reopened.locked)
      reopened.close()
      print("Saved and reopened", policy.label)
    }
    store.close()
  }
}

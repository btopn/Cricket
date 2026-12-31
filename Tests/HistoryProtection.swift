import CryptoKit
import LocalAuthentication
import SQLite3

@main struct ProtectionTests {
  @MainActor static func main() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appending(path: "history.sqlite")
    var now = Date()
    func open() -> Recents { Recents(url: file, clock: { now }) }
    func checkFiles() throws {
      for item in try FileManager.default.contentsOfDirectory(
        at: root, includingPropertiesForKeys: nil)
      {
        let bytes = try Data(contentsOf: item)
        precondition(bytes.range(of: Data("secret-marker".utf8)) == nil)
      }
    }
    func runSQL(_ sql: String) {
      var db: OpaquePointer?
      precondition(sqlite3_open(file.path, &db) == SQLITE_OK)
      defer { sqlite3_close(db) }
      precondition(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
    }
    if SecureEnclave.isAvailable
      && LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    {
      let context = LAContext()
      context.interactionNotAllowed = true
      let hardware = try HistoryLock.create()
      do {
        _ = try hardware.unlock(context)
        fatalError("Unexpected access without authentication")
      } catch {
        let failure = error as NSError
        precondition(
          failure.code == LAError.Code.notInteractive.rawValue
            || failure.code == Int(errSecInteractionNotAllowed), "Unexpected error: \(failure)")
        print("Secure Enclave denied noninteractive access:", failure.code)
      }
      if ProcessInfo.processInfo.environment["VERIFY_TOUCH_ID"] == "1" {
        let interactive = LAContext()
        interactive.localizedReason = "Verify a temporary Cricket test key"
        interactive.localizedFallbackTitle = ""
        let verified = try hardware.unlock(interactive)
        interactive.invalidate()
        let message = Data("temporary test".utf8)
        let opened = try HistoryLock.open(hardware.seal(message), using: verified)
        precondition(opened == message)
        print("Touch ID verified with a disposable hardware key")
      }
    } else {
      print("Hardware check skipped. Touch ID unavailable.")
    }
    // Substitute only the system authentication boundary for positive tests.
    let device = P256.KeyAgreement.PrivateKey()
    let envelope = try HistoryLock(device: Data(), publicKey: device.publicKey)
    let reader = try envelope.unwrap(device)
    // Exercise migration with a separate legacy reader and a fresh replacement.
    let oldDevice = P256.KeyAgreement.PrivateKey()
    let legacy = try HistoryLock(device: Data(), publicKey: oldDevice.publicKey, version: nil)
    let oldKey = try legacy.unwrap(oldDevice)
    var oldStore = open()
    oldStore.change(to: .quarter)
    oldStore.add("secret-marker legacy")
    try oldStore.apply(.enable, envelope: legacy, key: oldKey)
    oldStore.close()
    oldStore = open()
    precondition(oldStore.needsUpgrade && oldStore.locked)
    let stale = open()
    func upgrade() throws {
      try oldStore.apply(
        .upgrade, envelope: legacy, key: oldKey, replacement: envelope, newKey: reader)
    }
    runSQL(
      "CREATE TRIGGER fail_upgrade BEFORE UPDATE ON entries BEGIN SELECT RAISE(ABORT,'fixture'); END;"
    )
    do {
      try upgrade()
      fatalError("Expected rollback")
    } catch { precondition(oldStore.locked && oldStore.needsUpgrade) }
    runSQL("DROP TRIGGER fail_upgrade")
    oldStore.close()
    oldStore = open()
    try checkFiles()
    try upgrade()
    precondition(oldStore.entries.first?.text == "secret-marker legacy")
    precondition(!stale.add("secret-marker stale"))
    stale.close()
    oldStore.close()
    oldStore = open()
    precondition(oldStore.locked && !oldStore.needsUpgrade)
    do {
      try oldStore.apply(.unlock, envelope: envelope, key: oldKey)
      fatalError("Unexpected legacy reader access")
    } catch { precondition(oldStore.locked && oldStore.entries.isEmpty) }
    try oldStore.apply(.unlock, envelope: envelope, key: reader)
    precondition(oldStore.entries.first?.text == "secret-marker legacy")
    try checkFiles()
    oldStore.clear()
    try oldStore.apply(.disable, envelope: envelope, key: reader)
    oldStore.close()
    print("Legacy migration, interrupted upgrade, stale writer and old reader checks passed")
    var store = open()
    precondition(!store.protected && !store.locked)
    store.change(to: .quarter)
    let marker = "secret-marker \u{0} 🎙️ "
    store.setVisible(false)
    for i in 0..<96 { precondition(store.add(marker + String(i))) }
    store.setVisible(true)
    runSQL(
      "CREATE TRIGGER interrupt BEFORE UPDATE ON entries WHEN OLD.id=22 BEGIN SELECT RAISE(ABORT,'fixture'); END;"
    )
    do {
      try store.apply(.enable, envelope: envelope, key: reader)
      fatalError("Expected conversion to roll back")
    } catch { precondition(!store.protected) }
    runSQL("DROP TRIGGER interrupt")
    store.close()
    store = open()
    precondition(!store.protected && store.entries.first?.text == marker + "95")
    try store.apply(.enable, envelope: envelope, key: reader)
    try checkFiles()
    store.setVisible(false)
    precondition(store.locked && store.entries.isEmpty)
    precondition(store.add(marker + "while locked"))
    store.setVisible(true)
    store.clear()
    store.change(to: .session)
    precondition(store.policy == .quarter && store.locked && store.entries.isEmpty)
    store.close()
    try checkFiles()
    store = open()
    precondition(store.locked && store.entries.isEmpty)
    let loaded = store.protection!
    try store.apply(.unlock, envelope: loaded, key: loaded.unwrap(device))
    precondition(store.entries.first?.text == marker + "while locked")
    var count = store.entries.count
    while store.hasOlder {
      store.older()
      count += store.entries.count
    }
    precondition(count == 97 && store.entries.last?.text == marker + "0")
    store.lock()
    now.addTimeInterval(90 * 86400)
    store.refresh()
    try store.apply(.unlock, envelope: loaded, key: reader)
    precondition(store.entries.isEmpty && store.issue == nil)
    store.add("plain after opt-out")
    try store.apply(.disable, envelope: loaded, key: reader)
    store.close()
    store = open()
    precondition(!store.protected && store.entries.first?.text == "plain after opt-out")
    store.change(to: .session)
    store.add(marker + "session")
    try store.apply(.enable, envelope: envelope, key: reader)
    store.lock()
    store.add(marker + "session 2")
    precondition(store.entries.isEmpty)
    try store.apply(.unlock, envelope: envelope, key: reader)
    precondition(store.entries.count == 2)
    store.close()
    try checkFiles()
    store = open()
    precondition(store.locked && store.policy == .session)
    try store.apply(.unlock, envelope: envelope, key: reader)
    precondition(store.entries.isEmpty)
    print(
      "Protection migration, failed conversion rollback, locked writes, relaunch, paging, expiry, disable and session isolation passed"
    )
  }
}

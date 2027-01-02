import LocalAuthentication
import SQLite3

#if os(macOS)
  import AppKit
#else
  import UIKit
#endif

enum Retention: Int, CaseIterable, Identifiable {
  case session = 0
  case hour = 1
  case day = 24
  case week = 168
  case month = 720
  case quarter = 2160
  case year = 8760
  case forever = -1
  var id: Int { rawValue }
  // iOS decides when a background app ends, so "quit" would promise too much.
  #if os(macOS)
    private static let sessionLabel = "Until I quit"
  #else
    private static let sessionLabel = "Until Cricket closes"
  #endif
  var label: String {
    switch self {
    case .session: Self.sessionLabel
    case .hour: "1 hour"
    case .day: "1 day"
    case .week: "7 days"
    case .month: "30 days"
    case .quarter: "90 days"
    case .year: "1 year"
    case .forever: "Indefinitely"
    }
  }
  var duration: Double? { rawValue > 0 ? Double(rawValue) * 3600 : nil }
}

struct Dictation: Identifiable {
  let id: Int64
  let date: Date
  let text: String
}

private struct Stored {
  let id: Int64
  let date: Date
  var body: Data

  func converted(from previous: HistoryLock?, to next: HistoryLock?, using key: HistoryLock.Reader)
    throws -> Stored
  {
    let plain = try previous == nil ? body : HistoryLock.open(body, using: key)
    return Stored(id: id, date: date, body: try next?.seal(plain) ?? plain)
  }

  func read(_ key: HistoryLock.Reader?) throws -> Dictation {
    let data = try key.map { try HistoryLock.open(body, using: $0) } ?? body
    guard let text = String(data: data, encoding: .utf8) else { throw HistoryLock.Problem.damaged }
    return Dictation(id: id, date: date, text: text)
  }
}

private final class Archive {
  private var db: OpaquePointer?
  enum Problem: Error { case database }
  init(_ url: URL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    guard sqlite3_open(url.path, &db) == SQLITE_OK else { throw Problem.database }
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    try execute(
      """
      PRAGMA journal_mode=DELETE;
      PRAGMA secure_delete=ON;
      PRAGMA temp_store=MEMORY;
      PRAGMA cache_size=-256;
      PRAGMA auto_vacuum=FULL;
      CREATE TABLE IF NOT EXISTS settings (id INTEGER PRIMARY KEY, hours INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS entries (id INTEGER PRIMARY KEY AUTOINCREMENT,
        created REAL NOT NULL, body TEXT NOT NULL);
      CREATE INDEX IF NOT EXISTS expires ON entries(created);
      CREATE TABLE IF NOT EXISTS protection (id INTEGER PRIMARY KEY CHECK(id=1), envelope BLOB NOT NULL);
      CREATE TRIGGER IF NOT EXISTS protect_insert BEFORE INSERT ON entries
        WHEN EXISTS(SELECT 1 FROM protection) != (typeof(NEW.body)='blob')
        BEGIN SELECT RAISE(ABORT,'History protection changed'); END;
      """)
  }
  deinit { sqlite3_close(db) }

  private func execute(_ sql: String) throws {
    guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw Problem.database }
  }

  private func query(_ sql: String, _ row: (OpaquePointer) throws -> Void) throws {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement
    else { throw Problem.database }
    defer { sqlite3_finalize(statement) }
    while true {
      switch sqlite3_step(statement) {
      case SQLITE_ROW: try row(statement)
      case SQLITE_DONE: return
      default: throw Problem.database
      }
    }
  }

  func policy() throws -> Retention {
    var value = Retention.session
    try query("SELECT hours FROM settings WHERE id=1") { stmt in
      guard let policy = Retention(rawValue: Int(sqlite3_column_int64(stmt, 0)))
      else { throw Problem.database }
      value = policy
    }
    return value
  }

  func set(_ policy: Retention, now: Double) throws {
    try execute("BEGIN IMMEDIATE")
    do {
      try execute("INSERT OR REPLACE INTO settings VALUES(1, \(policy.rawValue))")
      if policy == .session { try clear() }
      if let duration = policy.duration { try prune(now - duration) }
      try execute("COMMIT")
    } catch {
      try? execute("ROLLBACK")
      throw error
    }
  }

  private func data(_ stmt: OpaquePointer, _ column: Int32) -> Data {
    guard let bytes = sqlite3_column_blob(stmt, column) else { return Data() }
    return Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, column)))
  }

  func protection() throws -> HistoryLock? {
    var lock: HistoryLock?
    try query("SELECT envelope FROM protection WHERE id=1") {
      lock = try JSONDecoder().decode(HistoryLock.self, from: data($0, 0))
    }
    return lock
  }

  private func write(_ sql: String, _ body: Data, date: Double? = nil) throws {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
      throw Problem.database
    }
    defer { sqlite3_finalize(stmt) }
    if let date, sqlite3_bind_double(stmt, 2, date) != SQLITE_OK { throw Problem.database }
    try body.withUnsafeBytes { bytes in
      defer { sqlite3_clear_bindings(stmt) }
      guard sqlite3_bind_blob(stmt, 1, bytes.baseAddress, Int32(bytes.count), nil) == SQLITE_OK,
        sqlite3_step(stmt) == SQLITE_DONE
      else { throw Problem.database }
    }
  }

  func insert(_ body: Data, at date: Double, protection expected: HistoryLock?) throws {
    // A second instance may have rotated the key since this store opened.
    try execute("BEGIN IMMEDIATE")
    do {
      guard try protection() == expected else { throw Problem.database }
      let value = expected != nil ? "?1" : "CAST(?1 AS TEXT)"
      try write("INSERT INTO entries(created,body) VALUES(?2,\(value))", body, date: date)
      try execute("COMMIT")
    } catch {
      try? execute("ROLLBACK")
      throw error
    }
  }

  // Change the key envelope and all rows together, keeping only one page in memory.
  func convert(from previous: HistoryLock?, to next: HistoryLock?, reader: HistoryLock.Reader)
    throws
  {
    try execute("BEGIN IMMEDIATE")
    do {
      guard try protection() == previous else { throw Problem.database }
      var cursor: Int64?
      while true {
        let rows = try page(before: cursor, limit: 30, encrypted: previous != nil)
        guard let last = rows.last else { break }
        for row in rows {
          let body = try row.converted(from: previous, to: next, using: reader).body
          let value = next == nil ? "CAST(?1 AS TEXT)" : "?1"
          try write("UPDATE entries SET body=\(value) WHERE id=\(row.id)", body)
        }
        cursor = last.id
      }
      try execute("DELETE FROM protection")
      if let next { try write("INSERT INTO protection VALUES(1,?)", JSONEncoder().encode(next)) }
      try execute("COMMIT")
    } catch {
      try? execute("ROLLBACK")
      throw error
    }
  }

  func clear() throws { try execute("DELETE FROM entries") }
  func prune(_ cutoff: Double) throws {
    try execute("DELETE FROM entries WHERE created <= \(cutoff)")
  }
  func oldest() throws -> Double? {
    var date: Double?
    try query("SELECT created FROM entries ORDER BY created LIMIT 1") {
      date = sqlite3_column_double($0, 0)
    }
    return date
  }

  func page(before: Int64?, limit: Int, encrypted: Bool) throws -> [Stored] {
    let filter = before.map { "WHERE id < \($0)" } ?? ""
    var rows: [Stored] = []
    try query("SELECT id,created,body FROM entries \(filter) ORDER BY id DESC LIMIT \(limit)") {
      s in
      guard sqlite3_column_type(s, 2) == (encrypted ? SQLITE_BLOB : SQLITE_TEXT) else {
        throw Problem.database
      }
      rows.append(
        Stored(
          id: sqlite3_column_int64(s, 0),
          date: Date(timeIntervalSince1970: sqlite3_column_double(s, 1)), body: data(s, 2)))
    }
    return rows
  }
}

@MainActor final class Recents: ObservableObject {
  static let location = URL.applicationSupportDirectory
    .appending(path: "Cricket/History/Recents.sqlite")
  private let url: URL?
  private let clock: () -> Date
  private var archive: Archive?
  private var session: [Stored] = []
  private var reader: HistoryLock.Reader?
  private var context: LAContext?
  private var failedToOpen = false
  @Published private(set) var protection: HistoryLock?
  @Published private(set) var authenticating = false
  var locked: Bool { protection != nil && reader == nil }
  var protected: Bool { protection != nil }
  private var visible: Bool
  private var timer: Timer?
  private var sequence: Int64 = 0
  private var cursors: [Int64] = []
  private let pageSize = 30
  @Published private(set) var entries: [Dictation] = []
  @Published private(set) var policy: Retention = .session
  @Published private(set) var hasOlder = false
  @Published var issue: String?
  var hasNewer: Bool { !cursors.isEmpty }

  init(url: URL? = nil, visible: Bool = true, clock: @escaping () -> Date = Date.init) {
    self.visible = visible
    self.url = url
    self.clock = clock
    guard let url, FileManager.default.fileExists(atPath: url.path) else { return }
    do {
      let db = try Archive(url)
      policy = try db.policy()
      protection = try db.protection()
      if policy != .session || protected { archive = db }
      refresh()
    } catch {
      failedToOpen = true
      issue = "Couldn’t open Recents. Saving is paused to protect your history."
    }
  }

  func setVisible(_ value: Bool) {
    visible = value
    if value {
      refresh(latest: true)
    } else {
      lock()
      if policy != .session { resetPage() }
    }
  }

  private func resetPage() {
    entries.removeAll()
    cursors.removeAll()
    hasOlder = false
  }

  func lock() {
    context?.invalidate()
    context = nil
    authenticating = false
    reader = nil
    if protected { resetPage() }
  }

  var needsUpgrade: Bool { protection?.needsUpgrade == true }
  enum Action { case enable, unlock, disable, upgrade }

  #if os(macOS)
    private static let unavailable = "Touch ID is unavailable. Check Touch ID in System Settings."
    private static var appIsActive: Bool { NSApp.isActive }
    private static func supported(_ type: LABiometryType) -> Bool { type == .touchID }
  #else
    private static let unavailable = "Face ID or Touch ID is unavailable. Check it in Settings."
    private static var appIsActive: Bool { UIApplication.shared.applicationState == .active }
    private static func supported(_ type: LABiometryType) -> Bool {
      type == .faceID || type == .touchID
    }
  #endif

  func authenticate(_ action: Action) {
    guard visible, !failedToOpen, !authenticating, url != nil else { return }
    let existing = protection
    guard
      (action == .enable && !protected) || (action == .unlock && locked && !needsUpgrade)
        || (action == .upgrade && locked && needsUpgrade)
        || (action == .disable && protected && !locked)
    else { return }
    let request = LAContext()
    request.localizedFallbackTitle = ""
    request.touchIDAuthenticationAllowableReuseDuration = 0
    guard request.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil),
      Self.supported(request.biometryType)
    else {
      issue = Self.unavailable
      return
    }
    request.localizedReason =
      switch action {
      case .upgrade: "Upgrade Cricket Recents to Touch ID only"
      case .enable: "Encrypt and lock Cricket Recents"
      case .unlock: "Unlock your Cricket dictations"
      case .disable: "Turn off encryption for Cricket Recents"
      }
    context = request
    authenticating = true
    issue = nil
    Task { [weak self] in
      let result = await Task.detached(priority: .userInitiated) {
        // Prove the new hardware key works before opening any legacy data.
        let replacement = action == .upgrade ? try HistoryLock.create() : nil
        let newKey = try replacement?.unlock(request)
        let envelope = try existing ?? HistoryLock.create()
        return (envelope, try envelope.unlock(request), replacement, newKey)
      }.result
      // The system authentication sheet can briefly deactivate Cricket.
      // Never reveal history if the user actually switched applications.
      for _ in 0..<10 where !Self.appIsActive {
        try? await Task.sleep(for: .milliseconds(50))
      }
      guard let self, self.context === request, self.visible else { return }
      guard Self.appIsActive else {
        self.lock()
        return
      }
      self.context = nil
      request.invalidate()
      defer { self.authenticating = false }
      do {
        let (envelope, key, replacement, newKey) = try result.get()
        try self.apply(
          action, envelope: envelope, key: key, replacement: replacement, newKey: newKey)
      } catch {
        if self.protected { self.lock() }
        self.issue =
          switch action {
          case .upgrade: "Upgrade didn’t finish. Your previous lock is unchanged."
          case .unlock: "Authentication didn’t complete. Your dictations are still locked."
          case .enable: "Encryption wasn’t enabled. Your previous settings are unchanged."
          case .disable: "Recents is still encrypted."
          }
      }
    }
  }

  func apply(
    _ action: Action, envelope: HistoryLock, key: HistoryLock.Reader,
    replacement: HistoryLock? = nil, newKey: HistoryLock.Reader? = nil
  ) throws {
    guard visible, let url, action == .enable ? !protected : protection == envelope else {
      throw HistoryLock.Problem.damaged
    }
    guard envelope.matches(key) else { throw HistoryLock.Problem.damaged }
    if action == .upgrade {
      guard needsUpgrade, let replacement, !replacement.needsUpgrade, let newKey,
        replacement.matches(newKey)
      else {
        throw HistoryLock.Problem.damaged
      }
    } else if needsUpgrade {
      throw HistoryLock.Problem.damaged
    }
    let next = action == .disable ? nil : (action == .upgrade ? replacement : envelope)
    if action != .unlock {
      let db = try archive ?? Archive(url)
      let converted = try session.map { row in
        try row.converted(from: protection, to: next, using: key)
      }
      try db.convert(from: protection, to: next, reader: key)
      session = converted
      archive = db
      protection = next
    }
    reader = next == nil ? nil : (action == .upgrade ? newKey : key)
    resetPage()
    refresh(latest: true)
  }

  func change(to next: Retention) {
    guard !failedToOpen, !locked, !authenticating, next != policy, let url else { return }
    do {
      let db = try archive ?? Archive(url)
      let now = clock().timeIntervalSince1970
      // Never resurrect expired items by extending a policy.
      if let duration = policy.duration { try db.prune(now - duration) }
      try db.set(next, now: now)
      archive = next == .session && !protected ? nil : db
      session.removeAll()
      issue = nil
      policy = next
      entries.removeAll()
      cursors.removeAll()
      hasOlder = false
      refresh()
    } catch { issue = "Couldn’t change retention. Your previous setting still applies." }
  }

  @discardableResult func add(_ text: String) -> Bool {
    guard !failedToOpen else { return false }
    let now = clock()
    do {
      let data = Data(text.utf8)
      let body = try protection?.seal(data) ?? data
      if policy != .session {
        guard let archive else { return false }
        try archive.insert(body, at: now.timeIntervalSince1970, protection: protection)
      } else {
        sequence += 1
        session.insert(Stored(id: sequence, date: now, body: body), at: 0)
        if session.count > pageSize { session.removeLast() }
      }
      issue = nil
      cursors.removeAll()
      refresh()
      return true
    } catch {
      issue = "Couldn’t save this dictation. Check available disk space and history settings."
      return false
    }
  }

  func clear() {
    guard !locked, !authenticating, !failedToOpen else { return }
    do {
      try archive?.clear()
      session.removeAll()
      if archive != nil { issue = nil }
      entries.removeAll()
      cursors.removeAll()
      hasOlder = false
      timer?.invalidate()
    } catch { issue = "Couldn’t clear saved history. Please try again." }
  }

  func older() {
    guard hasOlder, let id = entries.last?.id else { return }
    cursors.append(id)
    refresh()
  }
  func newer() {
    guard hasNewer else { return }
    cursors.removeLast()
    refresh()
  }

  func refresh(latest: Bool = false) {
    timer?.invalidate()
    guard !failedToOpen else { return }
    if latest {
      issue = nil
      cursors.removeAll()
    }
    do {
      if policy == .session {
        guard !locked && (visible || !protected) else { return }
        entries = try session.map { try $0.read(reader) }
        return
      }
      guard let archive else { return }
      if let duration = policy.duration {
        let now = clock().timeIntervalSince1970
        try archive.prune(now - duration)
        if let first = try archive.oldest() {
          let delay = max(0.05, first + duration - now)
          let next = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
          }
          RunLoop.main.add(next, forMode: .common)
          timer = next
        }
      }
      guard visible && !locked else { return }
      var page = try archive.page(before: cursors.last, limit: pageSize + 1, encrypted: protected)
      if page.isEmpty && hasNewer {
        cursors.removeAll()
        page = try archive.page(before: nil, limit: pageSize + 1, encrypted: protected)
      }
      hasOlder = page.count > pageSize
      entries = try page.prefix(pageSize).map { try $0.read(reader) }
    } catch {
      entries.removeAll()
      hasOlder = false
      issue = "Couldn’t refresh saved history. Reopen Recents to retry."
    }
  }

  func close() {
    lock()
    timer?.invalidate()
    session.removeAll()
    entries.removeAll()
    archive = nil
  }
}

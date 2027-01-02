import Foundation

// iOS gives keyboards no microphone, so the Cricket app listens and the keyboard
// is its remote control. They meet in a private App Group folder. The app owns
// status.json, the keyboard files commands, and a payload-free Darwin
// notification tells the other side to look.
struct Status: Codable, Equatable {
  enum Phase: String, Codable { case off, ready, recording, processing, rewriting }

  struct Result: Codable, Equatable {
    let id: UUID
    let text: String
    let date: Double
    // Keyboard dictations go straight into the field that asked for them.
    let fromKeyboard: Bool
  }

  var phase = Phase.off
  var id: UUID?
  var started = 0.0
  var samples: [Double] = []
  var draft = ""
  var result: Result?
  var message = ""
  var messageDate = 0.0
  var problem = false
  // Refreshed while the app is listening for commands.
  var beat = 0.0

  var active: Bool { phase == .recording || phase == .processing || phase == .rewriting }
  func alive(at now: Double = Date().timeIntervalSince1970) -> Bool {
    phase != .off && abs(now - beat) < Relay.patience
  }
}

struct Command: Codable {
  enum Action: String, Codable { case start, finish, discard, delivered }
  let action: Action
  let date: Double
  // The result a delivery receipt is for.
  var id: UUID?
}

enum Relay {
  static let beatInterval = 1.5
  static let patience = 4.0
  // An undelivered result waits this long for a keyboard to pick it up.
  static let shelfLife = 120.0
  static let statusBell = group + ".status"
  static let commandBell = group + ".command"

  static let group = Bundle.main.object(forInfoDictionaryKey: "CricketGroup") as? String ?? "group"
  static let defaults = UserDefaults(suiteName: group) ?? .standard
  static let folder: URL = {
    let fm = FileManager.default
    let root =
      fm.containerURL(forSecurityApplicationGroupIdentifier: group) ?? fm.temporaryDirectory
    return root.appendingPathComponent("Relay", isDirectory: true)
  }()

  private static let status = folder.appendingPathComponent("status.json")
  private static let inbox = folder.appendingPathComponent("Commands", isDirectory: true)
  private static let receipt = folder.appendingPathComponent("keyboard")

  static func prepare() {
    try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
  }

  // MARK: Status

  static func publish(_ value: Status) {
    guard let data = try? JSONEncoder().encode(value) else { return }
    try? data.write(to: status, options: .atomic)
    Bell.ring(statusBell)
  }

  static func read() -> Status {
    guard let data = try? Data(contentsOf: status),
      let value = try? JSONDecoder().decode(Status.self, from: data)
    else { return Status() }
    return value
  }

  // MARK: Commands

  // One file per command, so a receipt and the next start cannot overwrite each other.
  @discardableResult static func send(_ action: Command.Action, id: UUID? = nil) -> Bool {
    prepare()
    let command = Command(action: action, date: Date().timeIntervalSince1970, id: id)
    let name = String(format: "%017.6f-", command.date) + UUID().uuidString
    guard let data = try? JSONEncoder().encode(command),
      (try? data.write(to: inbox.appendingPathComponent(name), options: .atomic)) != nil
    else { return false }
    Bell.ring(commandBell)
    return true
  }

  static func drain(newerThan age: Double = 5) -> [Command] {
    let fm = FileManager.default
    let files = (try? fm.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil)) ?? []
    let now = Date().timeIntervalSince1970
    return files.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { file in
      defer { try? fm.removeItem(at: file) }
      guard let data = try? Data(contentsOf: file),
        let command = try? JSONDecoder().decode(Command.self, from: data),
        abs(now - command.date) < age
      else { return nil }
      return command
    }
  }

  // MARK: Setup

  // Only a keyboard with Full Access can leave this note for the setup screen.
  static func checkIn(fullAccess: Bool) {
    guard fullAccess else { return }
    prepare()
    try? Data("\(Date().timeIntervalSince1970)".utf8).write(to: receipt, options: .atomic)
  }
  static var keyboardHasChecked: Bool { FileManager.default.fileExists(atPath: receipt.path) }
}

// Settings the keyboard needs to read. The app is the only writer.
enum Preference {
  static let livePreview = "livePreview"
  static let liveTyping = "liveTyping"
  static let autoInsert = "paste"
  static let mode = "floatingMode"
  static let haptics = "haptics"

  static func bool(_ key: String, _ fallback: Bool) -> Bool {
    Relay.defaults.object(forKey: key) as? Bool ?? fallback
  }
  static var controlMode: FloatMode {
    FloatMode(rawValue: Relay.defaults.string(forKey: mode) ?? "") ?? .auto
  }
}

// Darwin notifications cross process boundaries and carry no content.
final class Bell {
  private let handler: () -> Void

  init(_ name: String, handler: @escaping () -> Void) {
    self.handler = handler
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque(),
      { _, observer, _, _, _ in
        guard let observer else { return }
        let bell = Unmanaged<Bell>.fromOpaque(observer).takeUnretainedValue()
        DispatchQueue.main.async { bell.handler() }
      }, name as CFString, nil, .deliverImmediately)
  }

  deinit {
    CFNotificationCenterRemoveEveryObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
  }

  static func ring(_ name: String) {
    CFNotificationCenterPostNotification(
      CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil,
      true)
  }
}

import AVFAudio
import AVFoundation
import SwiftUI

enum Warmth: Int, CaseIterable {
  case off = 0
  case minute = 1
  case five = 5
  case fifteen = 15
  case hour = 60
  var label: String {
    switch self {
    case .off: "Off"
    case .minute: "1 minute"
    case .hour: "1 hour"
    default: "\(rawValue) minutes"
    }
  }
}

enum Theme: String, CaseIterable {
  case dark = "Dark"
  case light = "Light"
  case system = "System"
  var icon: String {
    switch self {
    case .dark: "moon"
    case .light: "sun.max"
    case .system: "iphone"
    }
  }
  var scheme: ColorScheme? {
    switch self {
    case .dark: .dark
    case .light: .light
    case .system: nil
    }
  }
}

private func saved<T>(_ key: String, _ fallback: T) -> T {
  Relay.defaults.object(forKey: key) as? T ?? fallback
}

@MainActor final class DictationSession: ObservableObject {
  static let shared = DictationSession()
  enum Origin { case app, keyboard, remote }
  // A forgotten recording should not drain the battery.
  static let limit = 15 * 60.0

  // MARK: State

  @Published var panel: Panel?
  @Published private(set) var recording = false
  @Published private(set) var busy = false
  @Published private(set) var rewriting = false
  @Published private(set) var processingSince: Double?
  @Published private(set) var samples = Array(repeating: 0.0, count: 25)
  @Published private(set) var elapsed = 0
  @Published private(set) var draft = ""
  @Published private(set) var latest: String?
  @Published private(set) var status = ""
  @Published private(set) var notice = false
  // Cricket was opened by the keyboard. Show the way back.
  @Published private(set) var handoff = false
  @Published private(set) var warmUntil: Date?
  @Published private(set) var microphoneAllowed =
    AVAudioApplication.shared.recordPermission == .granted

  let recents = Recents(url: Recents.location, visible: false)
  let engine = Engine()
  private let microphone = Microphone()
  private let card = LiveCard()
  private var bell: Bell?
  private var origin = Origin.app
  private var id: UUID?
  private var started = Date()
  private var recordingURL: URL?
  private var result: Status.Result?
  private var messageDate = 0.0
  private var problem = false
  private var ticker: Timer?
  private var pulse: Timer?
  private var ticks = 0
  private var previewTask: Task<Void, Never>?
  private var settle: Task<Void, Never>?
  private var hide: Task<Void, Never>?

  // MARK: Settings

  private func save(_ value: Any, _ key: String) { Relay.defaults.set(value, forKey: key) }

  // Seeing your words as you speak is the point of the keyboard, so unlike the
  // Mac these start on.
  @Published var livePreview = saved(Preference.livePreview, true) {
    didSet {
      save(livePreview, Preference.livePreview)
      if !livePreview { stopPreview() }
    }
  }
  @Published var liveTyping = saved(Preference.liveTyping, false) {
    didSet { save(liveTyping, Preference.liveTyping) }
  }
  @Published var autoInsert = saved(Preference.autoInsert, true) {
    didSet { save(autoInsert, Preference.autoInsert) }
  }
  @Published var copies = saved("copies", true) { didSet { save(copies, "copies") } }
  @Published var haptics = saved(Preference.haptics, true) {
    didSet { save(haptics, Preference.haptics) }
  }
  @Published var mode = Preference.controlMode {
    didSet { save(mode.rawValue, Preference.mode) }
  }
  @Published var theme = Theme(rawValue: saved("theme", "")) ?? .dark {
    didSet { save(theme.rawValue, "theme") }
  }
  @Published var warmth = Warmth(rawValue: saved("warmth", 5)) ?? .five {
    didSet {
      save(warmth.rawValue, "warmth")
      if warmUntil != nil { rest() }
    }
  }
  @Published var liveActivity = saved("liveActivity", true) {
    didSet {
      save(liveActivity, "liveActivity")
      liveActivity ? refreshCard() : card.end()
    }
  }
  @Published var recordingSounds = saved("recordingSounds", true) {
    didSet {
      save(recordingSounds, "recordingSounds")
      if !recordingSounds {
        startCue?.stop()
        stopCue?.stop()
      }
    }
  }
  @Published var cueVolume = saved("cueVolume", 1.0) { didSet { save(cueVolume, "cueVolume") } }
  @Published var commands = saved("commands", true) { didSet { save(commands, "commands") } }
  @Published var rules = saved(
    "rules", "my signature => Best,\\nAlex\nquick thanks => Thanks for the update!")
  { didSet { save(rules, "rules") } }
  @Published var language = saved("language", "en") { didSet { save(language, "language") } }
  // App folders move when Cricket updates, so remember the pack's file name only.
  @Published var pack = saved("pack", "") { didSet { save(pack, "pack") } }
  @Published var vocabulary = saved("vocabulary", "") {
    didSet { save(vocabulary, "vocabulary") }
  }
  @Published var rewrite = saved("rewrite", false) { didSet { save(rewrite, "rewrite") } }
  @Published var endpoint = saved("endpoint", "") { didSet { save(endpoint, "endpoint") } }
  @Published var model = saved("model", "") { didSet { save(model, "model") } }
  @Published var token = ""
  @Published var prompt = saved(
    "prompt",
    "Remove filler words and correct punctuation. Preserve meaning and formatting. Return only the edited text."
  ) { didSet { save(prompt, "prompt") } }
  @Published var welcomed = saved("welcomed", false) { didSet { save(welcomed, "welcomed") } }

  // MARK: Model downloads

  @Published private(set) var transfer: ModelTransfer?
  @Published var downloadError = ""
  private(set) var downloadTask: Task<Void, Never>?
  var installing: String? { transfer?.id }

  var packPath: String {
    guard !pack.isEmpty else { return "" }
    let path = SpeechPack.folder.appendingPathComponent(pack).path
    return FileManager.default.fileExists(atPath: path) ? path : ""
  }

  func download(_ pack: SpeechPack) {
    guard installing == nil else { return }
    let current = ModelTransfer(id: pack.id)
    transfer = current
    downloadError = ""
    downloadTask = Task {
      defer {
        transfer = nil
        downloadTask = nil
      }
      do {
        let file = try await pack.install(engine: engine) { current.advance(to: $0) }
        Self.keepOutOfBackups(file)
        current.installed = true
        try? await Task.sleep(for: .milliseconds(850))
      } catch {
        if !Task.isCancelled { downloadError = error.localizedDescription }
      }
    }
  }

  func importModel(at source: URL) async throws {
    guard source.pathExtension.lowercased() == "tzf" else {
      throw Failure("Choose a local .tzf model file.")
    }
    guard !recording, !busy, installing == nil else { throw Failure("Cricket is busy. Try again.") }
    let scoped = source.startAccessingSecurityScopedResource()
    defer { if scoped { source.stopAccessingSecurityScopedResource() } }
    let fm = FileManager.default
    try fm.createDirectory(at: SpeechPack.folder, withIntermediateDirectories: true)
    let staging = SpeechPack.folder.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: staging) }
    try fm.copyItem(at: source, to: staging)
    let codes = try await engine.languages(at: staging)
    guard !recording, !busy else { throw Failure("Cricket is busy. Try again.") }
    let name =
      source.lastPathComponent == SpeechPack.bundled
      ? "imported-" + SpeechPack.bundled : source.lastPathComponent
    let destination = SpeechPack.folder.appendingPathComponent(name)
    if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
    try fm.moveItem(at: staging, to: destination)
    Self.keepOutOfBackups(destination)
    if !codes.contains(language) { language = codes[0] }
    pack = name
  }

  private static func keepOutOfBackups(_ url: URL) {
    var url = url
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? url.setResourceValues(values)
  }

  // MARK: Life cycle

  private init() {
    Relay.prepare()
    _ = Relay.drain(newerThan: 0)
    LiveCard.sweep()
    clearLeftovers()
    publish()
    bell = Bell(Relay.commandBell) { [weak self] in
      MainActor.assumeIsolated { self?.receive() }
    }
    microphone.lost = { [weak self] in self?.microphoneLost() }
    Remote.handle = { [weak self] action in
      switch action {
      case .start: self?.start(from: .remote)
      case .finish: self?.finish()
      case .discard: self?.finish(cancel: true)
      case .delivered: break
      }
    }
    if !packPath.isEmpty || pack.isEmpty { return }
    pack = ""
    language = "en"
  }

  // iOS can end an app without warning. Never leave a recording behind.
  private func clearLeftovers() {
    let fm = FileManager.default
    let files =
      (try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil))
    for file in files ?? [] where file.pathExtension == "wav" { try? fm.removeItem(at: file) }
  }

  func open(_ url: URL) {
    guard url.scheme == "cricket" else { return }
    switch url.host {
    case "dictate":
      // Another app can open this link too. Only a command filed by the
      // keyboard turns on the microphone.
      panel = nil
      receive(newerThan: 15)
    case "setup": panel = .setup
    case "recents": panel = .recents
    default: break
    }
  }

  func sceneChanged(_ phase: ScenePhase) {
    switch phase {
    case .active:
      refreshPermission()
      recents.refresh()
      refreshCard()
    case .background:
      handoff = false
      if !recents.authenticating { recents.lock() }
    default: break
    }
  }

  func refreshPermission() {
    microphoneAllowed = AVAudioApplication.shared.recordPermission == .granted
  }

  func requestMicrophone() {
    guard AVAudioApplication.shared.recordPermission == .undetermined else {
      openSystemSettings()
      return
    }
    Task {
      _ = await AVAudioApplication.requestRecordPermission()
      refreshPermission()
    }
  }

  private func receive(newerThan age: Double = 5) {
    for command in Relay.drain(newerThan: age) {
      switch command.action {
      case .start: start(from: .keyboard)
      case .finish: finish()
      case .discard: finish(cancel: true)
      case .delivered:
        if result?.id == command.id { result = nil }
        publish()
      }
    }
  }

  private func publish() {
    var value = Status()
    value.phase =
      recording
      ? .recording
      : rewriting ? .rewriting : busy && id != nil ? .processing : microphone.isOpen ? .ready : .off
    value.id = id
    value.started = started.timeIntervalSince1970
    value.samples = samples.map { ($0 * 100).rounded() / 100 }
    value.draft = draft
    if let result, Date().timeIntervalSince1970 - result.date < Relay.shelfLife {
      value.result = result
    }
    value.message = status
    value.messageDate = messageDate
    value.problem = problem
    value.beat = Date().timeIntervalSince1970
    Relay.publish(value)
  }

  private func display(_ message: String, transient: Bool = true, problem: Bool = false) {
    status = message
    self.problem = problem
    messageDate = Date().timeIntervalSince1970
    hide?.cancel()
    notice = transient
    if transient {
      hide = Task {
        try? await Task.sleep(for: .seconds(3.5))
        if !Task.isCancelled { notice = false }
      }
    }
    publish()
  }

  // MARK: Sounds

  private static func cue(_ name: String) -> AVAudioPlayer? {
    guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
    let player = try? AVAudioPlayer(contentsOf: url)
    player?.prepareToPlay()
    return player
  }
  private lazy var startCue = Self.cue("CricketStart")
  private lazy var stopCue = Self.cue("CricketStop")

  func playCue(starting: Bool) {
    guard recordingSounds, cueVolume > 0 else { return }
    let sound = starting ? startCue : stopCue
    (starting ? stopCue : startCue)?.stop()
    sound?.currentTime = 0
    sound?.volume = Float(cueVolume)
    sound?.play()
  }

  func previewCue() {
    guard !recording, !busy else { return }
    playCue(starting: true)
  }

  // MARK: Dictating

  func toggle() {
    if busy { return }
    recording ? finish() : start(from: .app)
  }

  func start(from origin: Origin) {
    guard !recording, !busy else { return }
    self.origin = origin
    settle?.cancel()
    processingSince = nil
    notice = false
    latest = nil
    id = nil
    draft = ""
    busy = true
    let foreground = UIApplication.shared.applicationState != .background
    Task {
      defer {
        busy = false
        publish()
      }
      if AVAudioApplication.shared.recordPermission != .granted {
        guard await AVAudioApplication.requestRecordPermission() else {
          refreshPermission()
          display("Allow microphone access in Settings.", problem: true)
          return
        }
        refreshPermission()
      }
      do {
        if !microphone.isOpen {
          // A link can arrive a moment before the app becomes active.
          for _ in 0..<40 where UIApplication.shared.applicationState != .active {
            try? await Task.sleep(for: .milliseconds(50))
          }
          try microphone.open()
        }
        let url = FileManager.default.temporaryDirectory
          .appendingPathComponent(UUID().uuidString + ".wav")
        try microphone.record(to: url)
        recordingURL = url
        id = UUID()
        started = Date()
        result = nil
        warmUntil = nil
        samples = Array(repeating: 0, count: 25)
        elapsed = 0
        recording = true
        // Check again, because Cricket can come forward while the microphone opens.
        handoff = origin == .keyboard && UIApplication.shared.applicationState != .background
        playCue(starting: true)
        // Overlap the first model load with recording. Recognition retries on failure.
        Task { [engine, packPath] in try? await engine.prepare(pack: packPath) }
        startPreview(url)
        beginTicking()
        beginPulse()
        UIApplication.shared.isIdleTimerDisabled = true
        display("Listening", transient: false)
        refreshCard()
      } catch {
        release()
        id = nil
        display(
          foreground
            ? error.localizedDescription : "Open Cricket to start the microphone.", problem: true)
      }
    }
  }

  private func beginTicking() {
    ticks = 0
    let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.tick() }
    }
    RunLoop.main.add(timer, forMode: .common)
    ticker = timer
  }

  private func tick() {
    guard recording else { return }
    let level = microphone.level()
    // Buffers and ticks drift apart. Hold the last reading between buffers.
    samples = Array(samples.dropFirst()) + [level < 0 ? samples.last ?? 0 : level]
    let time = microphone.elapsed
    if elapsed != Int(time) { elapsed = Int(time) }
    publish()
    ticks += 1
    if ticks % 12 == 0 { refreshCard() }
    if time >= Self.limit { finish() }
  }

  // Tell the keyboard Cricket is listening for commands, and let go on time.
  private func beginPulse() {
    guard pulse == nil else { return }
    let timer = Timer(timeInterval: Relay.beatInterval, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        if let warmUntil = self.warmUntil, warmUntil <= Date() {
          self.release()
        } else {
          self.publish()
        }
      }
    }
    RunLoop.main.add(timer, forMode: .common)
    pulse = timer
  }

  private func startPreview(_ url: URL) {
    stopPreview()
    guard livePreview || liveTyping else { return }
    let whole = liveTyping
    previewTask = Task { [weak self, engine, packPath, language, vocabulary] in
      do {
        try await engine.preview(
          url, pack: packPath, language: language, vocabulary: vocabulary, completeDraft: whole
        ) { [weak self] text in
          guard !Task.isCancelled, let self, self.recording else { return }
          self.draft = text
        }
      } catch {
        guard !Task.isCancelled, let self, self.recording else { return }
        self.draft = ""
      }
    }
  }

  private func stopPreview() {
    previewTask?.cancel()
    previewTask = nil
  }

  func finish(cancel: Bool = false) {
    guard recording, let url = recordingURL else { return }
    recordingURL = nil
    ticker?.invalidate()
    ticker = nil
    stopPreview()
    recording = false
    UIApplication.shared.isIdleTimerDisabled = false
    if cancel {
      microphone.cancel()
      try? FileManager.default.removeItem(at: url)
      playCue(starting: false)
      draft = ""
      id = nil
      display("Recording discarded")
      rest()
      return
    }
    settle?.cancel()
    processingSince = CACurrentMediaTime()
    busy = true
    display("Transcribing on iPhone…", transient: false)
    refreshCard()
    // Without a warm microphone, iOS would suspend Cricket mid-sentence.
    let extra = UIApplication.shared.beginBackgroundTask(withName: "Transcribe")
    Task {
      await transcribe(url)
      try? FileManager.default.removeItem(at: url)
      draft = ""
      busy = false
      rewriting = false
      publish()
      rest()
      let remaining = max(0, 0.40 - (CACurrentMediaTime() - (processingSince ?? 0)))
      settle = Task {
        try? await Task.sleep(for: .seconds(remaining))
        if !Task.isCancelled { processingSince = nil }
      }
      UIApplication.shared.endBackgroundTask(extra)
    }
  }

  private func transcribe(_ url: URL) async {
    let processor =
      rewrite ? Rewrite(endpoint: endpoint, model: model, token: token, prompt: prompt) : nil
    do {
      try await microphone.finish()
      playCue(starting: false)
      let raw = try await engine.recognize(
        url, pack: packPath, language: language, vocabulary: vocabulary)
      try? FileManager.default.removeItem(at: url)
      var output = commands ? Commands.apply(raw, rules: rules) : raw
      var problem: String?
      if let processor {
        rewriting = true
        publish()
        // A failed rewrite still delivers what was said.
        do { output = try await processor.run(output) } catch {
          problem = "Rewrite failed · Original text kept"
        }
      }
      if !recents.add(output) { problem = "Couldn’t save to Recents" }
      deliver(output, problem: problem)
    } catch {
      display(error.localizedDescription, problem: true)
    }
  }

  private func deliver(_ text: String, problem: String?) {
    latest = text
    let fromKeyboard = origin == .keyboard
    // Encrypted history never leaves an unclaimed plain copy for the keyboard.
    if fromKeyboard || !recents.protected {
      result = Status.Result(
        id: id ?? UUID(), text: text, date: Date().timeIntervalSince1970,
        fromKeyboard: fromKeyboard)
    }
    if !fromKeyboard && copies {
      UIPasteboard.general.string = text
      display(problem ?? "Copied · Saved in Recents", problem: problem != nil)
    } else {
      display(problem ?? "Saved in Recents", problem: problem != nil)
    }
  }

  func copy(_ text: String) { UIPasteboard.general.string = text }

  // MARK: Keeping the microphone ready

  private func rest() {
    guard microphone.isOpen, !recording, !busy else { return }
    guard warmth != .off else {
      release()
      return
    }
    warmUntil = Date() + Double(warmth.rawValue) * 60
    refreshCard()
    publish()
  }

  func release() {
    guard !recording else { return }
    microphone.close()
    pulse?.invalidate()
    pulse = nil
    warmUntil = nil
    card.end()
    publish()
  }

  private func microphoneLost() {
    if recording {
      finish()
      Task {
        while busy { try? await Task.sleep(for: .milliseconds(50)) }
        release()
      }
    } else if !busy {
      release()
    }
  }

  private func refreshCard() {
    guard liveActivity, microphone.isOpen else { return }
    var state = DictationAttributes.ContentState()
    state.phase = recording ? .recording : busy ? .processing : .ready
    state.started = started
    state.until = warmUntil ?? started
    state.samples = recording ? samples.suffix(19).map { ($0 * 50).rounded() / 50 } : []
    card.show(state)
  }
}

@MainActor func openSystemSettings() {
  UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
}

import AVFoundation
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate, ObservableObject
{
  @Published var panel: Panel?
  @Published var recording = false {
    didSet { item?.menu?.item(withTag: 101)?.isHidden = !recording }
  }
  @Published var busy = false { didSet { hud?.refresh(animated: true) } }
  @Published private(set) var rewriting = false
  @Published private(set) var processingSince: Double?
  private var settle: Task<Void, Never>?

  func beginProcessing() {
    settle?.cancel()
    processingSince = CACurrentMediaTime()
    busy = true
  }

  func endProcessing() {
    busy = false
    rewriting = false
    // Let even a fast result finish the fold. Delivery and the next
    // recording never wait for this purely visual tail.
    let remaining = max(0, 0.40 - (CACurrentMediaTime() - (processingSince ?? 0)))
    settle = Task { [weak self] in
      try? await Task.sleep(for: .seconds(remaining))
      guard !Task.isCancelled else { return }
      self?.processingSince = nil
      self?.hud?.refresh(animated: true)
    }
  }
  @Published var status = "Ready to dictate"
  @Published var level = 0.0
  @Published var elapsed = 0
  let recents: Recents
  init(historyURL: URL? = nil) {
    recents = Recents(url: historyURL, visible: false)
    super.init()
  }
  @objc private func refreshHistory() { recents.refresh() }
  func applicationDidBecomeActive(_ notification: Notification) {
    refreshHistory()
    refreshPasteAccess()
  }
  func applicationDidResignActive(_ notification: Notification) {
    if !recents.authenticating { recents.lock() }
  }
  @objc private func lockHistory() { recents.lock() }
  @Published var token = ""
  @Published var shortcutReady = false
  @Published private(set) var shortcut = DictationShortcut.saved()
  @Published private(set) var capturingShortcut = false
  @Published private(set) var shortcutMessage: String?
  @Published private(set) var pendingShortcut: DictationShortcut?
  @Published private(set) var heldModifiers: UInt32 = 0
  private var pressedKeys = Set<UInt16>()
  private var invalidChord = false
  private var keyMonitor: Any?
  private var handlerInstalled = false

  func cancelShortcutCapture() {
    if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    keyMonitor = nil
    if capturingShortcut && hotkey == nil && handlerInstalled {
      hotkey = shortcut.register()
      shortcutReady = hotkey != nil
    }
    pressedKeys.removeAll()
    invalidChord = false
    pendingShortcut = nil
    heldModifiers = 0
    capturingShortcut = false
    shortcutMessage = nil
  }

  func toggleShortcutCapture() {
    if capturingShortcut {
      cancelShortcutCapture()
      return
    }
    guard !busy, !recording else { return }
    NSApp.keyWindow?.makeFirstResponder(nil)
    // Let the editor see both edges of the currently registered shortcut too.
    if let hotkey { UnregisterEventHotKey(hotkey) }
    hotkey = nil
    capturingShortcut = true
    shortcutMessage = nil
    keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) {
      [weak self] event in
      guard let self else { return event }
      if event.type == .flagsChanged {
        self.updateModifiers(event.modifierFlags)
        return event
      }
      if event.type == .keyUp {
        self.release(event.keyCode)
      } else if !event.isARepeat {
        self.capture(event)
      }
      return nil
    }
  }

  func updateModifiers(_ flags: NSEvent.ModifierFlags) {
    guard capturingShortcut else { return }
    let next = DictationShortcut.modifiers(for: flags)
    let added = next & ~heldModifiers
    heldModifiers = next
    if added != 0 && !invalidChord {
      shortcutMessage = nil
      if next.nonzeroBitCount > 2 {
        rejectChord()
      } else if let key = pendingShortcut {
        pendingShortcut = DictationShortcut(key: key.key, modifiers: next, name: key.name)
      }
    }
    finishIfReleased()
  }

  func capture(_ event: NSEvent) {
    guard capturingShortcut else { return }
    if event.keyCode == kVK_Escape {
      cancelShortcutCapture()
      return
    }
    guard pressedKeys.insert(event.keyCode).inserted else { return }
    heldModifiers = DictationShortcut.modifiers(for: event.modifierFlags)
    guard !invalidChord, pendingShortcut == nil, heldModifiers.nonzeroBitCount <= 2,
      let candidate = DictationShortcut.read(event)
    else {
      rejectChord()
      return
    }
    shortcutMessage = nil
    pendingShortcut = candidate
  }

  func release(_ code: UInt16) {
    guard capturingShortcut, pressedKeys.remove(code) != nil else { return }
    finishIfReleased()
  }

  private func rejectChord() {
    invalidChord = true
    pendingShortcut = nil
    shortcutMessage = "Use one or two modifiers and one key."
  }

  private func finishIfReleased() {
    guard heldModifiers == 0 && pressedKeys.isEmpty else { return }
    defer {
      pendingShortcut = nil
      invalidChord = false
    }
    guard !invalidChord, let candidate = pendingShortcut else { return }
    guard (1...2).contains(candidate.modifiers.nonzeroBitCount) else {
      shortcutMessage = "Include ⌥, ⌃, ⇧ or ⌘."
      return
    }
    guard handlerInstalled, let replacement = candidate.register() else {
      shortcutMessage = "That shortcut is unavailable. Try another."
      return
    }
    hotkey = replacement
    shortcut = candidate
    shortcutReady = true
    UserDefaults.standard.set(
      try? JSONEncoder().encode(candidate), forKey: DictationShortcut.preference)
    cancelShortcutCapture()
  }
  @Published var liveTyping = UserDefaults.standard.bool(forKey: "liveTyping") {
    didSet { UserDefaults.standard.set(liveTyping, forKey: "liveTyping") }
  }
  private var typing: LiveTyping?
  private var liveEdit: Task<Void, Never>?
  private var pendingDraft: String?
  private var clickMonitor: Any?
  private var focusCheck: Task<Void, Never>?
  @Published private(set) var typingHint = ""

  @Published var livePreview = UserDefaults.standard.bool(forKey: "livePreview") {
    didSet {
      UserDefaults.standard.set(livePreview, forKey: "livePreview")
      if !livePreview { stopPreview() }
    }
  }
  @Published private(set) var draft = ""
  private var previewTask: Task<Void, Never>?

  func startPreview(_ url: URL) {
    stopPreview()
    guard livePreview else { return }
    let completeDraft = liveTyping && paste
    if completeDraft {
      typingHint = typing == nil ? "Click a text field" : "Typing live"
      if typing == nil {
        // A deliberate click, not an app switch or auto-focused search box,
        // chooses the first destination. Never re-attach after typing starts.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) {
          [weak self] event in
          guard let point = event.cgEvent?.location,
            let app = NSWorkspace.shared.frontmostApplication
          else { return }
          self?.checkClickedField(at: point, in: app)
        }
      }
    }
    previewTask = Task { [weak self, engine, pack, language, vocabulary] in
      do {
        try await engine.preview(
          url, pack: pack, language: language, vocabulary: vocabulary, completeDraft: completeDraft
        ) {
          [weak self] text in
          guard !Task.isCancelled, let self, self.recording else { return }
          self.receiveDraft(text)
        }
      } catch {
        guard !Task.isCancelled, let self, self.recording else { return }
        self.draft = "Preview unavailable · Still recording"
      }
    }
  }

  private func stopWaitingForField() {
    focusCheck?.cancel()
    focusCheck = nil
    if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
    clickMonitor = nil
  }

  func checkClickedField(at point: CGPoint, in app: NSRunningApplication) {
    guard recording, livePreview, liveTyping, paste, typing == nil else { return }
    focusCheck?.cancel()
    focusCheck = Task { [weak self] in
      // Give web editors time to publish the clicked field and caret.
      for delay in [25, 50, 100, 180] {
        do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
        guard let self, self.recording, self.livePreview, self.liveTyping, self.paste,
          self.typing == nil, !Task.isCancelled
        else { return }
        guard let editor = LiveTyping(app, clickedAt: point)
        else { continue }
        self.target = app
        self.typing = editor
        self.typingHint = "Typing live"
        self.stopWaitingForField()
        self.flushDraft()
        return
      }
    }
  }

  func receiveDraft(_ text: String) {
    guard recording, livePreview else { return }
    draft = String(text.suffix(240))
    guard liveTyping, paste, typing?.stopped != true else { return }
    pendingDraft = text
    flushDraft()
  }

  private func flushDraft() {
    guard let typing, !typing.stopped, liveEdit == nil, pendingDraft != nil else { return }
    // Drafts are snapshots. Coalesce updates arriving during a long catch-up
    // write, then reconcile the latest snapshot before going idle.
    liveEdit = Task { @MainActor [weak self] in
      guard let self else { return }
      defer { self.liveEdit = nil }
      while self.recording, self.typing === typing, self.livePreview, self.liveTyping,
        self.paste, !typing.stopped, let text = self.pendingDraft
      {
        if Self.shortcutHeld {
          try? await Task.sleep(for: .milliseconds(40))
          continue
        }
        self.pendingDraft = nil
        let updated = await typing.updateDraft(text)
        guard self.recording, self.typing === typing else { return }
        self.typingHint =
          updated
          ? "Typing live"
          : (typing.canFallback || !typing.stopped ? "Paste on finish" : "Typing paused")
      }
    }
  }

  func stopPreview() {
    stopWaitingForField()
    if liveEdit != nil { typing?.finishStreaming() }
    pendingDraft = nil
    previewTask?.cancel()
    previewTask = nil
    if !draft.isEmpty { draft = "" }
    typingHint = ""
  }

  @Published var paste = UserDefaults.standard.object(forKey: "paste") as? Bool ?? true {
    didSet {
      UserDefaults.standard.set(paste, forKey: "paste")
      if paste { refreshPasteAccess() }
    }
  }
  @Published private(set) var pasteAccess = CGPreflightPostEventAccess()
  private var accessWatch: Task<Void, Never>?

  @discardableResult func refreshPasteAccess() -> Bool {
    let allowed = CGPreflightPostEventAccess()
    if pasteAccess != allowed { pasteAccess = allowed }
    return allowed
  }

  func enablePasteAccess() {
    guard !refreshPasteAccess() else { return }
    // Never issue a second system prompt alongside the Settings deep link.
    if UserDefaults.standard.bool(forKey: "requestedPostEventAccess") {
      permissions("Accessibility")
    } else {
      UserDefaults.standard.set(true, forKey: "requestedPostEventAccess")
      _ = CGRequestPostEventAccess()
    }
    accessWatch?.cancel()
    accessWatch = Task { [weak self] in
      for _ in 0..<120 {
        guard !Task.isCancelled, let self, !self.refreshPasteAccess() else { return }
        try? await Task.sleep(for: .milliseconds(500))
      }
    }
  }

  @Published var commands = UserDefaults.standard.object(forKey: "commands") as? Bool ?? true {
    didSet { UserDefaults.standard.set(commands, forKey: "commands") }
  }
  @Published var rules =
    UserDefaults.standard.object(forKey: "rules") as? String
    ?? "my signature => Best,\\nAlex\nquick thanks => Thanks for the update!"
  { didSet { UserDefaults.standard.set(rules, forKey: "rules") } }
  @Published var language = UserDefaults.standard.object(forKey: "language") as? String ?? "en" {
    didSet { UserDefaults.standard.set(language, forKey: "language") }
  }
  @Published var pack = UserDefaults.standard.object(forKey: "pack") as? String ?? "" {
    didSet { UserDefaults.standard.set(pack, forKey: "pack") }
  }
  static func initialVocabulary(in defaults: UserDefaults) -> String {
    let key = "removedSampleVocabulary"
    if !defaults.bool(forKey: key) {
      if defaults.string(forKey: "vocabulary") == "Cricket, TinyASR" {
        defaults.removeObject(forKey: "vocabulary")
      }
      defaults.set(true, forKey: key)
    }
    return defaults.string(forKey: "vocabulary") ?? ""
  }

  @Published var vocabulary = App.initialVocabulary(in: .standard) {
    didSet { UserDefaults.standard.set(vocabulary, forKey: "vocabulary") }
  }
  @Published var rewrite = UserDefaults.standard.object(forKey: "rewrite") as? Bool ?? false {
    didSet { UserDefaults.standard.set(rewrite, forKey: "rewrite") }
  }
  @Published var endpoint =
    UserDefaults.standard.object(forKey: "endpoint") as? String
    ?? "http://127.0.0.1:11434/v1/chat/completions"
  { didSet { UserDefaults.standard.set(endpoint, forKey: "endpoint") } }
  @Published var model = UserDefaults.standard.object(forKey: "model") as? String ?? "" {
    didSet { UserDefaults.standard.set(model, forKey: "model") }
  }
  @Published var prompt =
    UserDefaults.standard.object(forKey: "prompt") as? String
    ?? "Remove filler words and correct punctuation. Preserve meaning and formatting. Return only the edited text."
  { didSet { UserDefaults.standard.set(prompt, forKey: "prompt") } }
  @Published private(set) var transfer: ModelTransfer?
  var installing: String? { transfer?.id }
  @Published var downloadError = ""
  var downloadTask: Task<Void, Never>?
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
        _ = try await pack.install(engine: engine) { percent in
          current.advance(to: percent)
        }
        current.installed = true
        try? await Task.sleep(for: .milliseconds(850))
      } catch {
        if !Task.isCancelled { downloadError = error.localizedDescription }
      }
    }
  }
  let engine = Engine()
  private var recorder: AVAudioRecorder?
  private var target: NSRunningApplication?
  private var timer: Timer?
  private var hotkey: EventHotKeyRef?
  private var item: NSStatusItem!
  enum Theme: String, CaseIterable {
    case dark = "Dark"
    case light = "Light"
    case system = "System"
    var icon: String {
      switch self {
      case .dark: "moon"
      case .light: "sun.max"
      case .system: "desktopcomputer"
      }
    }
    var appearance: NSAppearance? {
      switch self {
      case .dark: NSAppearance(named: .darkAqua)
      case .light: NSAppearance(named: .aqua)
      case .system: nil
      }
    }
  }
  @Published var theme =
    Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .dark
  {
    didSet {
      UserDefaults.standard.set(theme.rawValue, forKey: "theme")
      if oldValue != theme && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        for target in [window, window?.attachedSheet] {
          guard let target, target.isVisible, let layer = target.contentView?.layer else {
            continue
          }
          let fade = CATransition()
          fade.type = .fade
          fade.duration = 0.24
          fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
          layer.add(fade, forKey: "CricketAppearance")
        }
      }
      NSApp.appearance = theme.appearance
    }
  }
  private var window: NSWindow!
  private var hud: FloatingPanel!
  @Published var samples = Array(repeating: 0.0, count: 25)
  @Published var hovered = false
  @Published var notice = false
  @Published var mode =
    FloatMode(rawValue: UserDefaults.standard.string(forKey: "floatingMode") ?? "") ?? .auto
  {
    didSet {
      UserDefaults.standard.set(mode.rawValue, forKey: "floatingMode")
      hud?.refresh(animated: true)
      modeMenu?.submenu = floatingMenu(includeActions: false)
    }
  }
  private var modeMenu: NSMenuItem?
  var expanded: Bool {
    mode.expanded(active: recording || busy || processingSince != nil)
  }
  private var hideTask: Task<Void, Never>?
  private let toggleItem = NSMenuItem(
    title: "Start dictation", action: #selector(toggle), keyEquivalent: "")

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(refreshHistory),
      name: NSWorkspace.didWakeNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(refreshHistory),
      name: .NSSystemClockDidChange, object: nil)
    for name in [
      NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
      NSWorkspace.sessionDidResignActiveNotification,
    ] {
      NSWorkspace.shared.notificationCenter.addObserver(
        self, selector: #selector(lockHistory), name: name, object: nil)
    }
    let bar = NSMenu()
    let application = NSMenu()
    bar.addItem(withTitle: "Cricket", action: nil, keyEquivalent: "").submenu = application
    application.addItem(
      withTitle: "Hide Cricket", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    application.addItem(
      withTitle: "Quit Cricket", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    for (index, entry) in [
      ("Open Cricket", "macwindow", #selector(show), ""),
      ("Recents", "clock.arrow.circlepath", #selector(openHistory), ""),
      ("Settings…", "slider.horizontal.3", #selector(openSettings), ","),
    ].enumerated() {
      let row = application.insertItem(
        withTitle: entry.0, action: entry.2, keyEquivalent: entry.3, at: index)
      row.target = self
      row.image = NSImage(systemSymbolName: entry.1, accessibilityDescription: nil)
    }
    application.insertItem(.separator(), at: 3)
    let edit = NSMenu(title: "Edit")
    bar.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
    for (title, key, action) in [
      ("Undo", "z", "undo:"), ("Redo", "Z", "redo:"), ("Cut", "x", "cut:"), ("Copy", "c", "copy:"),
      ("Paste", "v", "paste:"), ("Select All", "a", "selectAll:"),
    ] {
      edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
    }
    let windowMenu = NSMenu(title: "Window")
    bar.addItem(withTitle: "Window", action: nil, keyEquivalent: "").submenu = windowMenu
    windowMenu.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    NSApp.mainMenu = bar
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 420, height: 244),
      styleMask: [.titled, .closable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.standardWindowButton(.miniaturizeButton)?.isHidden = true
    window.standardWindowButton(.zoomButton)?.isHidden = true
    window.collectionBehavior.insert(.fullScreenNone)
    window.isReleasedWhenClosed = false
    window.title = "Cricket"
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    let dashboard = NSHostingView(rootView: Dashboard(app: self))
    dashboard.sizingOptions = []
    // Keep AppKit in charge of window sizing when SwiftUI presents larger sheets.
    let container = window.contentView!
    dashboard.frame = container.bounds
    dashboard.autoresizingMask = [.width, .height]
    container.addSubview(dashboard)
    window.minSize = window.frame.size
    window.maxSize = window.frame.size
    window.center()
    window.delegate = self
    NSApp.appearance = theme.appearance
    window.backgroundColor = NSColor.cricketBackground
    hud = FloatingPanel(owner: self)
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = Brand.mark()
    let menu = NSMenu()
    menu.delegate = self
    menu.autoenablesItems = false
    menu.minimumWidth = 264
    let header = NSMenuItem()
    header.view = NSHostingView(rootView: MenuHeader(app: self))
    header.view?.frame.size = NSSize(width: 264, height: 60)
    menu.addItem(header)
    menu.addItem(.separator())
    @discardableResult func action(
      _ title: String, _ symbol: String, _ selector: Selector,
      key: String = ""
    ) -> NSMenuItem {
      let row = menu.addItem(withTitle: title, action: selector, keyEquivalent: key)
      row.target = self
      row.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      return row
    }
    toggleItem.target = self
    menu.addItem(toggleItem)
    let discardItem = action("Discard Recording", "trash", #selector(discard))
    discardItem.tag = 101
    discardItem.isHidden = true
    menu.addItem(.separator())
    modeMenu = action("Floating Control", "capsule", #selector(show))
    modeMenu?.submenu = floatingMenu(includeActions: false)
    action("Auto-Paste", "clipboard", #selector(togglePaste)).tag = 102
    action("Recording Sounds", "speaker.wave.2", #selector(toggleSounds)).tag = 103
    menu.addItem(.separator())
    action("Open Cricket", "macwindow", #selector(show))
    action("Recents", "clock.arrow.circlepath", #selector(openHistory))
    action("Settings…", "slider.horizontal.3", #selector(openSettings), key: ",")
    menu.addItem(.separator())
    action("Quit Cricket", "power", #selector(quitCricket), key: "q")
    item.menu = menu
    var event = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let installed = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, _ in
        DispatchQueue.main.async { (NSApp.delegate as? App)?.toggle() }
        return noErr
      }, 1, &event, nil, nil)
    handlerInstalled = installed == noErr
    if handlerInstalled { hotkey = shortcut.register() }
    shortcutReady = hotkey != nil
    show()
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    (menu.items.first?.view as? NSHostingView<MenuHeader>)?.rootView = MenuHeader(app: self)
    refreshPasteAccess()
    toggleItem.title = recording ? "Finish Dictation" : busy ? "Processing…" : "Start Dictation"
    toggleItem.isEnabled = !busy && !capturingShortcut
    toggleItem.image = NSImage(
      systemSymbolName: recording ? "stop.circle.fill" : "waveform", accessibilityDescription: nil)
    menu.item(withTag: 102)?.state = paste ? .on : .off
    menu.item(withTag: 102)?.isEnabled = !((recording || busy) && liveTyping && livePreview)
    menu.item(withTag: 103)?.state = recordingSounds ? .on : .off
    modeMenu?.title = "Floating Control · " + mode.rawValue
  }

  @objc private func togglePaste() { paste.toggle() }
  @objc private func toggleSounds() { recordingSounds.toggle() }
  @objc private func quitCricket() { NSApp.terminate(nil) }

  @objc private func openSettings() {
    show()
    panel = .general
  }
  @objc private func openHistory() {
    show()
    panel = .recents
  }
  func floatingMenu(includeActions: Bool = true) -> NSMenu {
    let menu = NSMenu()
    for style in FloatMode.allCases {
      let choice = menu.addItem(
        withTitle: style.rawValue, action: #selector(selectMode(_:)), keyEquivalent: "")
      choice.state = mode == style ? .on : .off
      choice.image = style.menuPreview
      choice.toolTip = style.description
      choice.target = self
    }
    guard includeActions else { return menu }
    menu.addItem(.separator())
    let discardItem = menu.addItem(
      withTitle: "Discard recording", action: #selector(discard), keyEquivalent: "")
    discardItem.target = self
    discardItem.tag = 101
    discardItem.isHidden = !recording
    menu.addItem(withTitle: "Open Cricket", action: #selector(show), keyEquivalent: "").target =
      self
    return menu
  }
  @objc private func discard() { finish(cancel: true) }
  @objc private func selectMode(_ item: NSMenuItem) {
    if let style = FloatMode(rawValue: item.title) { mode = style }
  }
  func applicationDidChangeScreenParameters(_ notification: Notification) { hud?.refresh() }
  func windowDidEndSheet(_ notification: Notification) {
    // SwiftUI can re-enable resizing on the parent after dismissing a sheet.
    DispatchQueue.main.async { [weak self] in
      guard let window = self?.window, window.attachedSheet == nil else { return }
      window.styleMask.remove(.resizable)
    }
  }

  func windowWillClose(_ notification: Notification) {
    guard notification.object as? NSWindow === window else { return }
    panel = nil
    NSApp.setActivationPolicy(.accessory)
    hud.orderFrontRegardless()
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

  @objc func show() {
    if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    hud.orderFrontRegardless()
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return false
  }

  private func display(_ message: String, transient: Bool = false) {
    status = message
    item.button?.toolTip = message
    hideTask?.cancel()
    notice = transient
    hud.refresh(animated: true)
    hud.orderFrontRegardless()
    if transient {
      hideTask = Task {
        try? await Task.sleep(for: .seconds(3))
        if !Task.isCancelled {
          notice = false
        }
      }
    }
  }

  @Published var recordingSounds =
    UserDefaults.standard.object(forKey: "recordingSounds") as? Bool ?? true
  {
    didSet {
      UserDefaults.standard.set(recordingSounds, forKey: "recordingSounds")
      if !recordingSounds {
        startCue?.stop()
        stopCue?.stop()
      }
    }
  }
  @Published var cueVolume = UserDefaults.standard.object(forKey: "cueVolume") as? Double ?? 1.0 {
    didSet {
      UserDefaults.standard.set(cueVolume, forKey: "cueVolume")
      startCue?.volume = Float(cueVolume)
      stopCue?.volume = Float(cueVolume)
    }
  }

  private let startCue = NSSound(named: "CricketStart")
  private let stopCue = NSSound(named: "CricketStop")

  func previewCue() {
    guard recordingSounds, !recording, !busy else { return }
    // Rewind even if another slider release just started a preview.
    startCue?.stop()
    startCue?.currentTime = 0
    playCue(starting: true)
  }

  func playCue(starting: Bool) {
    guard recordingSounds, cueVolume > 0 else { return }
    let sound = starting ? startCue : stopCue
    (starting ? stopCue : startCue)?.stop()
    sound?.volume = Float(cueVolume)
    sound?.play()
  }

  enum DiscardPhase { case idle, collecting, closing }
  @Published private(set) var discardPhase = DiscardPhase.idle
  private var discardTask: Task<Void, Never>?

  // Only the visual tail is deferred. The mic is stopped and the file removed first.
  func animateDiscard() {
    guard hovered, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
    discardTask?.cancel()
    discardPhase = .collecting
    discardTask = Task { [weak self] in
      do {
        try await Task.sleep(for: .seconds(SignalView.discardDuration))
        self?.discardPhase = .closing
        try await Task.sleep(for: .milliseconds(165))
        self?.discardPhase = .idle
        self?.hud?.refresh(animated: true)
      } catch { return }
    }
  }

  @objc func toggle() {
    if capturingShortcut { return }
    if busy { return }
    if recording {
      finish()
      return
    }
    typing = nil
    discardTask?.cancel()
    discardPhase = .idle
    target = NSWorkspace.shared.frontmostApplication
    if livePreview && liveTyping && paste, let target { typing = LiveTyping(target) }
    settle?.cancel()
    processingSince = nil
    notice = false
    status = "Starting microphone…"
    busy = true
    Task { [self] in
      guard await AVCaptureDevice.requestAccess(for: .audio) else {
        typing = nil
        busy = false
        display("Allow microphone access in System Settings.", transient: true)
        return
      }
      let url = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString + ".wav")
      do {
        let mic = try AVAudioRecorder(
          url: url,
          settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
          ])
        mic.isMeteringEnabled = true
        guard mic.record() else { throw Failure("Couldn’t start the microphone.") }
        recorder = mic
        playCue(starting: true)
        // Overlap the first model load with recording. Recognition retries on failure.
        Task { [engine, pack] in try? await engine.prepare(pack: pack) }
        recording = true
        startPreview(url)
        samples = Array(repeating: 0, count: 25)
        elapsed = 0
        item.button?.image = NSImage(
          systemSymbolName: "record.circle.fill", accessibilityDescription: "Recording")
        display("Listening")
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
          Task { @MainActor in
            guard let self, let mic = self.recorder else { return }
            if !mic.isRecording {
              self.finish()
              return
            }
            mic.updateMeters()
            self.level = max(0, min(1, (Double(mic.averagePower(forChannel: 0)) + 55) / 50))
            self.samples = Array(self.samples.dropFirst()) + [self.level]
            self.elapsed = Int(mic.currentTime)
          }
        }
      } catch {
        typing = nil
        try? FileManager.default.removeItem(at: url)
        display(error.localizedDescription, transient: true)
      }
      busy = false
    }
  }

  func finish(cancel: Bool = false) {
    guard let mic = recorder else { return }
    timer?.invalidate()
    timer = nil
    stopPreview()
    recorder = nil
    mic.stop()
    playCue(starting: false)
    recording = false
    level = 0
    item.button?.image = Brand.mark()
    let url = mic.url
    if cancel {
      try? FileManager.default.removeItem(at: url)
      animateDiscard()
      guard typing != nil else {
        display("Recording discarded", transient: true)
        return
      }
      busy = true
      Task {
        let cleared = await clearLiveTyping()
        busy = false
        display(
          cleared ? "Recording discarded" : "Discarded · Check the draft in your editor",
          transient: true)
      }
      return
    }
    transcribe(url)
  }

  @discardableResult private func clearLiveTyping() async -> Bool {
    await liveEdit?.value
    defer { typing = nil }
    guard let typing, typing.attempted else { return true }
    if typing.canFallback { return true }
    return await typing.replace(with: "")
  }

  func transcribe(_ url: URL) {
    beginProcessing()
    display("Transcribing on Mac…")
    let processor =
      rewrite ? Rewrite(endpoint: endpoint, model: model, token: token, prompt: prompt) : nil
    Task {
      defer {
        typing = nil
        endProcessing()
        try? FileManager.default.removeItem(at: url)
      }
      do {
        let raw = try await engine.recognize(
          url, pack: pack, language: language, vocabulary: vocabulary)
        try? FileManager.default.removeItem(at: url)
        var output = commands ? Commands.apply(raw, rules: rules) : raw
        if let processor {
          rewriting = true
          display("Rewriting…")
          do { output = try await processor.run(output) } catch {
            let cleared = await clearLiveTyping()
            if remember(output) {
              display(
                cleared
                  ? "Original saved in Recents. " + error.localizedDescription
                  : "Original in Recents · Check draft in editor", transient: true)
            }
            return
          }
        }
        if remember(output) { await deliver(output) } else { await clearLiveTyping() }
      } catch {
        let cleared = await clearLiveTyping()
        display(
          error.localizedDescription + (cleared ? "" : " Check your editor for draft text."),
          transient: true)
      }
    }
  }

  private func remember(_ text: String) -> Bool {
    guard recents.add(text) else {
      let alert = NSAlert()
      alert.messageText = "Cricket couldn’t save your dictation"
      alert.informativeText =
        "Check available disk space. You can still copy this result before closing."
      alert.addButton(withTitle: "Copy dictation")
      alert.addButton(withTitle: "Discard")
      if alert.runModal() == .alertFirstButtonReturn {
        _ = copy(text)
      } else {
        display("Dictation discarded", transient: true)
      }
      return false
    }
    return true
  }

  @discardableResult func copy(_ text: String) -> Bool {
    NSPasteboard.general.clearContents()
    guard NSPasteboard.general.setString(text, forType: .string) else {
      display("Couldn’t copy to clipboard", transient: true)
      return false
    }
    status = "Copied to clipboard"
    return true
  }

  private func deliver(_ text: String) async {
    await liveEdit?.value
    guard paste, let target, target.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else {
      display("Saved in Recents", transient: true)
      return
    }
    guard target.isActive, !target.isTerminated else {
      display("App changed · Saved in Recents", transient: true)
      return
    }
    if let typing {
      guard livePreview, liveTyping else {
        display("Saved in Recents", transient: true)
        return
      }
      if !typing.stopped, !Self.shortcutHeld, await typing.replace(with: text) {
        if copy(text) { display("Dictation updated", transient: true) }
        return
      }
      // If a field ignored the first edit, preserve Auto-Paste. Never insert
      // a second transcript after a caret move or a partially applied edit.
      guard !typing.stopped || typing.canFallback else {
        if copy(text) { display("Typing stopped · Final text copied", transient: true) }
        return
      }
    }
    guard copy(text) else { return }
    let board = NSPasteboard.general
    let revision = board.changeCount
    guard refreshPasteAccess() else {
      display("Copied · Allow Auto-Paste in Settings", transient: true)
      return
    }

    // Let the stop shortcut finish and give the destination a turn to regain focus.
    try? await Task.sleep(for: .milliseconds(45))
    for _ in 0..<25 {
      if !Self.shortcutHeld || Task.isCancelled { break }
      try? await Task.sleep(for: .milliseconds(20))
    }
    if let typing {
      guard paste, !Task.isCancelled, !Self.shortcutHeld, board.changeCount == revision,
        refreshPasteAccess(), await typing.preparePaste()
      else {
        display("Paste skipped · Final text copied", transient: true)
        return
      }
    }
    guard !Task.isCancelled, paste, !Self.shortcutHeld, board.changeCount == revision,
      typing?.readyToPaste != false,
      target.isActive, !target.isTerminated, refreshPasteAccess(),
      Self.sendPaste({ $0.postToPid(target.processIdentifier) })
    else {
      display("Paste skipped · Saved in Recents", transient: true)
      return
    }
    display("Paste sent to " + (target.localizedName ?? "app"), transient: true)
  }

  private static var shortcutHeld: Bool {
    !NSEvent.modifierFlags.intersection([.control, .option, .shift, .command]).isEmpty
  }

  static func sendPaste(_ post: (CGEvent) -> Void) -> Bool {
    guard
      let down = CGEvent(
        keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
      let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
    else { return false }
    down.flags = .maskCommand
    up.flags = .maskCommand
    post(down)
    post(up)
    return true
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard typing != nil, recording else { return .terminateNow }
    stopPreview()
    Task {
      await clearLiveTyping()
      sender.reply(toApplicationShouldTerminate: true)
    }
    return .terminateLater
  }

  func applicationWillTerminate(_ notification: Notification) {
    accessWatch?.cancel()
    cancelShortcutCapture()
    if let hotkey { UnregisterEventHotKey(hotkey) }
    recents.close()
    stopPreview()
    recorder?.stop()
    if let url = recorder?.url { try? FileManager.default.removeItem(at: url) }
  }
}

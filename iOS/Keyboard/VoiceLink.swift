import QuartzCore
import SwiftUI

@MainActor protocol VoiceHost: AnyObject {
  var document: TextTarget { get }
  var hasAccess: Bool { get }
  func openCricket(_ page: String, completion: @escaping (Bool) -> Void)
  func documentChanged()
  func tap()
}

// Follows the app's status and puts finished dictations into the text field.
@MainActor final class VoiceLink: ObservableObject {
  @Published private(set) var status = Status()
  @Published private(set) var processingSince: Double?
  @Published private(set) var discarding = false
  @Published private(set) var canUndo = false
  // A dictation this keyboard did not see being recorded, or could not place.
  @Published private(set) var offer: Status.Result?
  @Published private(set) var note = ""
  @Published private(set) var mode = Preference.controlMode
  @Published private(set) var showsDraft = true

  weak var host: VoiceHost?
  private var bell: Bell?
  private var watch: Timer?
  private var witnessed: UUID?
  private var handled: UUID?
  private var draft = LiveDraft()
  private var lead: String?
  private var noted = 0.0
  private var settle: Task<Void, Never>?
  private var starting: Task<Void, Never>?
  private var undoTimer: Task<Void, Never>?
  private var noteTimer: Task<Void, Never>?

  // MARK: Visibility

  func appear() {
    mode = Preference.controlMode
    showsDraft = Preference.bool(Preference.livePreview, true)
    witnessed = nil
    draft = LiveDraft()
    lead = nil
    noted = Date().timeIntervalSince1970
    bell = Bell(Relay.statusBell) { [weak self] in
      MainActor.assumeIsolated { self?.refresh() }
    }
    // The app stops ringing when iOS ends it. Notice that too.
    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.refresh() }
    }
    RunLoop.main.add(timer, forMode: .common)
    watch = timer
    refresh()
  }

  func disappear() {
    bell = nil
    watch?.invalidate()
    watch = nil
    for task in [settle, starting, undoTimer, noteTimer] { task?.cancel() }
    processingSince = nil
    discarding = false
    canUndo = false
    witnessed = nil
  }

  // MARK: Following the app

  func refresh() {
    var next = Relay.read()
    let now = Date().timeIntervalSince1970
    if !next.alive(at: now) {
      next.phase = .off
      next.samples = []
      next.draft = ""
    }
    follow(next, now: now)
    next.beat = 0
    next.result = nil
    if next != status { status = next }
  }

  private func follow(_ next: Status, now: Double) {
    if next.phase == .recording {
      starting?.cancel()
      settle?.cancel()
      if processingSince != nil { processingSince = nil }
      if let id = next.id, id != witnessed {
        witnessed = id
        draft = LiveDraft()
        lead = nil
        clearUndo()
        offer = nil
        note = ""
      }
      if !next.draft.isEmpty, Preference.bool(Preference.liveTyping, false),
        Preference.bool(Preference.autoInsert, true)
      {
        place(next.draft)
      }
    } else if next.active {
      if processingSince == nil { processingSince = CACurrentMediaTime() }
    } else if let since = processingSince, settle == nil || settle!.isCancelled {
      // Let even a fast result finish folding the waveform.
      settle = Task { [weak self] in
        try? await Task.sleep(for: .seconds(max(0, 0.4 - (CACurrentMediaTime() - since))))
        guard !Task.isCancelled else { return }
        self?.processingSince = nil
        self?.settle = nil
      }
    }

    if let result = next.result, result.id != handled, now - result.date < Relay.shelfLife {
      if result.id == witnessed && Preference.bool(Preference.autoInsert, true) {
        receive(result)
      } else if offer != result {
        offer = result
      }
    } else if offer != nil, next.result?.id != offer?.id || now - offer!.date >= Relay.shelfLife {
      offer = nil
    }

    // Discarded, or nothing was heard. Take back what was typed on the way.
    if let witnessed, !next.active, next.id != witnessed || next.result?.id != witnessed {
      if handled != witnessed && !draft.text.isEmpty {
        draft.replace(with: "", in: target)
        host?.documentChanged()
      }
      self.witnessed = nil
    }

    if next.problem && next.messageDate > noted && now - next.messageDate < 4 {
      noted = next.messageDate
      show(next.message)
    }
  }

  // MARK: Writing

  private final class Nowhere: TextTarget {
    var textBefore: String? { nil }
    func insert(_ text: String) {}
    func deleteBackward() {}
  }
  private var target: TextTarget { host?.document ?? Nowhere() }

  @discardableResult private func place(_ text: String) -> Bool {
    if lead == nil { lead = LiveDraft.lead(for: text, after: target.textBefore) }
    let before = draft.text
    let placed = draft.replace(with: (lead ?? "") + text, in: target)
    if draft.text != before { host?.documentChanged() }
    return placed
  }

  private func receive(_ result: Status.Result) {
    guard place(result.text) else {
      // Someone edited the draft. Leave their text alone and offer the final version.
      draft = LiveDraft()
      lead = nil
      offer = result
      witnessed = nil
      return
    }
    complete(result)
  }

  private func complete(_ result: Status.Result) {
    handled = result.id
    offer = nil
    Relay.send(.delivered, id: result.id)
    host?.tap()
    canUndo = true
    undoTimer?.cancel()
    undoTimer = Task { [weak self] in
      try? await Task.sleep(for: .seconds(6))
      if !Task.isCancelled { self?.canUndo = false }
    }
  }

  func insertOffer() {
    guard let offer else { return }
    draft = LiveDraft()
    lead = nil
    if place(offer.text) { complete(offer) }
  }

  func undo() {
    guard canUndo else { return }
    clearUndo()
    if draft.replace(with: "", in: target) { host?.documentChanged() }
  }

  // The person moved on, so the inserted text is theirs now.
  func typed() { if canUndo { clearUndo() } }

  private func clearUndo() {
    undoTimer?.cancel()
    if canUndo { canUndo = false }
  }

  // MARK: Controls

  func toggle() {
    host?.tap()
    switch status.phase {
    case .recording: Relay.send(.finish)
    case .processing, .rewriting: break
    case .off, .ready: start()
    }
  }

  private func start() {
    guard host?.hasAccess == true else {
      show("Allow Full Access to dictate")
      open("setup")
      return
    }
    clearUndo()
    let listening = status.phase != .off || Relay.read().alive()
    guard Relay.send(.start) else {
      show("Open Cricket to finish setup")
      return
    }
    guard listening else {
      open("dictate")
      return
    }
    // iOS may have ended Cricket since its last sign of life.
    starting?.cancel()
    starting = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(900))
      guard !Task.isCancelled, let self, !self.status.active else { return }
      self.open("dictate")
    }
  }

  func discard() {
    guard status.phase == .recording, !discarding else { return }
    host?.tap()
    Relay.send(.discard)
    discarding = true
    Task { [weak self] in
      try? await Task.sleep(for: .seconds(SignalView.discardDuration + 0.16))
      self?.discarding = false
    }
  }

  func open(_ page: String) {
    host?.openCricket(page) { [weak self] opened in
      if !opened { self?.show("Open the Cricket app to continue") }
    }
  }

  private func show(_ message: String) {
    note = message
    noteTimer?.cancel()
    noteTimer = Task { [weak self] in
      try? await Task.sleep(for: .seconds(4))
      if !Task.isCancelled { self?.note = "" }
    }
  }
}

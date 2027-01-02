import SwiftUI
import UIKit

private final class Surface: UIInputView, UIInputViewAudioFeedback {
  var enableInputClicksWhenVisible: Bool { true }
}

final class KeyboardViewController: UIInputViewController {
  private let link = VoiceLink()
  private let keys = KeysView()
  private lazy var page = Page(self)
  private var height: NSLayoutConstraint?
  private let impact = UIImpactFeedbackGenerator(style: .light)
  private var haptics = true

  override func loadView() {
    let surface = Surface(frame: .zero, inputViewStyle: .keyboard)
    surface.allowsSelfSizing = true
    view = surface
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    link.host = self
    keys.host = self
    let bar = UIHostingController(rootView: VoiceBar(link: link))
    bar.view.backgroundColor = .clear
    bar.safeAreaRegions = []
    addChild(bar)
    for part in [bar.view!, keys] {
      part.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(part)
    }
    bar.didMove(toParent: self)
    let height = view.heightAnchor.constraint(equalToConstant: 280)
    height.priority = .init(999)
    self.height = height
    NSLayoutConstraint.activate([
      height,
      bar.view.topAnchor.constraint(equalTo: view.topAnchor),
      bar.view.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      bar.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      bar.view.heightAnchor.constraint(equalToConstant: VoiceBar.height),
      keys.topAnchor.constraint(equalTo: bar.view.bottomAnchor),
      keys.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      keys.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      keys.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    Relay.checkIn(fullAccess: hasAccess)
    haptics = Preference.bool(Preference.haptics, true)
    adapt()
    link.appear()
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    link.disappear()
    keys.reset()
  }

  override func viewWillLayoutSubviews() {
    super.viewWillLayoutSubviews()
    let compact = traitCollection.verticalSizeClass == .compact
    let target = VoiceBar.height + (compact ? 156 : 220)
    if height?.constant != target { height?.constant = target }
    keys.showsGlobe = needsInputModeSwitchKey
  }

  override func textWillChange(_ textInput: UITextInput?) {}
  override func textDidChange(_ textInput: UITextInput?) { adapt() }
  override func selectionDidChange(_ textInput: UITextInput?) { adapt() }

  // Each field can ask for its own keys, colors and return label.
  private func adapt() {
    let proxy = textDocumentProxy
    let style: UIUserInterfaceStyle =
      switch proxy.keyboardAppearance {
      case .dark: .dark
      case .light: .light
      default: .unspecified
      }
    if overrideUserInterfaceStyle != style { overrideUserInterfaceStyle = style }
    keys.configure(
      type: proxy.keyboardType ?? .default, returnKey: proxy.returnKeyType ?? .default,
      returnEnabled: !(proxy.enablesReturnKeyAutomatically ?? false) || proxy.hasText)
    keys.autoShift(shouldCapitalize)
  }

  private var shouldCapitalize: Bool {
    let proxy = textDocumentProxy
    let before = proxy.documentContextBeforeInput ?? ""
    switch proxy.autocapitalizationType ?? .sentences {
    case .none: return false
    case .allCharacters: return true
    case .words: return before.last?.isWhitespace ?? true
    default:
      guard let last = before.last else { return true }
      if last.isNewline { return true }
      guard last.isWhitespace else { return false }
      let text = before.reversed().drop { $0.isWhitespace }
      return text.first.map { ".!?…".contains($0) } ?? true
    }
  }
}

// MARK: Voice

extension KeyboardViewController: VoiceHost {
  fileprivate final class Page: TextTarget {
    private weak var owner: UIInputViewController?
    init(_ owner: UIInputViewController) { self.owner = owner }
    var textBefore: String? { owner?.textDocumentProxy.documentContextBeforeInput }
    func insert(_ text: String) { owner?.textDocumentProxy.insertText(text) }
    func deleteBackward() { owner?.textDocumentProxy.deleteBackward() }
  }

  var document: TextTarget { page }

  var hasAccess: Bool {
    #if targetEnvironment(simulator)
      // The simulator has no Full Access switch to test against.
      true
    #else
      hasFullAccess
    #endif
  }

  func documentChanged() { keys.autoShift(shouldCapitalize) }

  func tap() {
    guard haptics, hasAccess else { return }
    impact.impactOccurred()
  }

  func openCricket(_ page: String, completion: @escaping (Bool) -> Void) {
    let url = URL(string: "cricket://" + page)!
    guard let extensionContext else {
      completion(openThroughResponders(url))
      return
    }
    extensionContext.open(url) { [weak self] opened in
      DispatchQueue.main.async {
        completion(opened || self?.openThroughResponders(url) == true)
      }
    }
  }

  // Some iOS versions ignore extensionContext.open from keyboards.
  private func openThroughResponders(_ url: URL) -> Bool {
    var responder: UIResponder? = self
    while let current = responder {
      if let application = current as? UIApplication {
        application.open(url, options: [:], completionHandler: nil)
        return true
      }
      responder = current.next
    }
    return false
  }
}

// MARK: Typing

extension KeyboardViewController: KeysHost {
  func pressed() {
    UIDevice.current.playInputClick()
    tap()
  }

  func type(_ text: String) {
    link.typed()
    textDocumentProxy.insertText(text)
    keys.autoShift(shouldCapitalize)
  }

  func space(afterSpace: Bool) {
    link.typed()
    let before = Array((textDocumentProxy.documentContextBeforeInput ?? "").suffix(2))
    if afterSpace, before.count == 2, before[1] == " ", before[0].isLetter || before[0].isNumber {
      textDocumentProxy.deleteBackward()
      textDocumentProxy.insertText(". ")
    } else {
      textDocumentProxy.insertText(" ")
    }
    keys.autoShift(shouldCapitalize)
  }

  func delete(word: Bool) {
    link.typed()
    if word, let before = textDocumentProxy.documentContextBeforeInput, !before.isEmpty {
      let trimmed = before.reversed()
      let spaces = trimmed.prefix { $0.isWhitespace }.count
      let letters = trimmed.dropFirst(spaces).prefix { !$0.isWhitespace }.count
      for _ in 0..<max(1, spaces + letters) { textDocumentProxy.deleteBackward() }
    } else {
      textDocumentProxy.deleteBackward()
    }
    keys.autoShift(shouldCapitalize)
  }

  func moveCursor(by offset: Int) {
    link.typed()
    textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
  }

  func connectGlobe(_ button: UIButton) {
    button.addTarget(
      self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
  }
}

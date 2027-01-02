import UIKit

@MainActor protocol KeysHost: AnyObject {
  func pressed()
  func type(_ text: String)
  func space(afterSpace: Bool)
  func delete(word: Bool)
  func moveCursor(by offset: Int)
  func connectGlobe(_ button: UIButton)
}

enum Plane { case letters, numbers, symbols, pad }

enum Key: Equatable {
  case text(String)
  case shift, delete
  case plane(Plane)
  case globe, space, enter, gap

  var letter: String? {
    if case .text(let value) = self { return value }
    return nil
  }
}

private struct Slot {
  let key: Key
  var width: CGFloat = 1
  // Space kept clear on the inner side of shift and delete.
  var leading: CGFloat = 0
  var trailing: CGFloat = 0
}

// One view tracks every finger, so fast typing with two thumbs never drops a
// letter and a touch between two keys goes to the nearer one.
final class KeysView: UIView {
  weak var host: KeysHost? { didSet { rebuild() } }
  var showsGlobe = true { didSet { if oldValue != showsGlobe { rebuild() } } }

  private enum Shift { case off, on, locked }
  private final class Press {
    enum Mode {
      case key
      case cursor(CGFloat)
      case accents(Int)
      case done
    }
    var cap: KeyCap
    var mode = Mode.key
    var timer: Timer?
    var repeats = 0
    init(_ cap: KeyCap) { self.cap = cap }
  }

  private var plane = Plane.letters
  private var shift = Shift.on
  private var automatic = true
  private var shiftTap = 0.0
  private var shiftHeld = false
  private var shiftUsed = false
  private var spaceTap = 0.0
  private var type = UIKeyboardType.default
  private var returnKey = UIReturnKeyType.default
  private var returnEnabled = true
  private var rows: [[(slot: Slot, cap: KeyCap)]] = []
  private var presses: [UITouch: Press] = [:]
  private let bubble = Bubble()

  init() {
    super.init(frame: .zero)
    isMultipleTouchEnabled = true
    backgroundColor = .clear
    addSubview(bubble)
    rebuild()
  }
  required init?(coder: NSCoder) { fatalError() }

  // MARK: Setup

  func configure(type: UIKeyboardType, returnKey: UIReturnKeyType, returnEnabled: Bool) {
    guard
      type != self.type || returnKey != self.returnKey || returnEnabled != self.returnEnabled
    else { return }
    if type != self.type {
      plane =
        switch type {
        case .numberPad, .decimalPad, .asciiCapableNumberPad: .pad
        case .numbersAndPunctuation: .numbers
        default: .letters
        }
    }
    self.type = type
    self.returnKey = returnKey
    self.returnEnabled = returnEnabled
    rebuild()
  }

  func autoShift(_ capitalize: Bool) {
    guard shift != .locked, !shiftHeld else { return }
    if capitalize {
      if shift == .off {
        shift = .on
        automatic = true
        refresh()
      }
    } else if shift == .on && automatic {
      shift = .off
      refresh()
    }
  }

  func reset() {
    for press in presses.values { press.timer?.invalidate() }
    presses = [:]
    bubble.isHidden = true
    shiftHeld = false
    shift = .off
    if plane == .numbers || plane == .symbols, type != .numbersAndPunctuation { plane = .letters }
    rebuild()
  }

  private func letters(_ text: String, width: CGFloat = 1) -> [Slot] {
    text.map { Slot(key: .text(String($0)), width: width) }
  }

  private var layout: [[Slot]] {
    let delete = Slot(key: .delete, width: 1.5, leading: 0.16)
    let bottom: [Slot] = {
      let home: Plane = plane == .letters ? .numbers : .letters
      var row = [Slot(key: .plane(home), width: showsGlobe ? 1.25 : 2.5)]
      if showsGlobe { row.append(Slot(key: .globe, width: 1.25)) }
      let extras =
        switch type {
        case .emailAddress: ["@", "."]
        case .URL, .webSearch: [".", "/"]
        case .twitter: ["@", "#"]
        default: [String]()
        }
      row.append(Slot(key: .space, width: 5 - CGFloat(extras.count)))
      row += extras.map { Slot(key: .text($0)) }
      row.append(Slot(key: .enter, width: 2.5))
      return row
    }()
    switch plane {
    case .letters:
      return [
        letters("qwertyuiop"), letters("asdfghjkl"),
        [Slot(key: .shift, width: 1.5, trailing: 0.16)] + letters("zxcvbnm") + [delete], bottom,
      ]
    case .numbers:
      return [
        letters("1234567890"), letters("-/:;()$&@\""),
        [Slot(key: .plane(.symbols), width: 1.5, trailing: 0.16)] + letters(".,?!'", width: 1.4)
          + [delete], bottom,
      ]
    case .symbols:
      return [
        letters("[]{}#%^*+="), letters("_\\|~<>€£¥•"),
        [Slot(key: .plane(.numbers), width: 1.5, trailing: 0.16)] + letters(".,?!'", width: 1.4)
          + [delete], bottom,
      ]
    case .pad:
      let third = 10.0 / 3
      let point = type == .decimalPad ? Locale.current.decimalSeparator ?? "." : nil
      return [
        letters("123", width: third), letters("456", width: third), letters("789", width: third),
        [
          Slot(key: point.map { .text($0) } ?? (showsGlobe ? .globe : .gap), width: third),
          Slot(key: .text("0"), width: third), Slot(key: .delete, width: third),
        ],
      ]
    }
  }

  private func rebuild() {
    for press in presses.values where press.timer != nil && press.cap.key != .delete {
      press.timer?.invalidate()
    }
    bubble.isHidden = true
    rows.joined().forEach { $0.cap.removeFromSuperview() }
    rows = layout.map { row in
      row.map { slot in
        let cap = KeyCap(slot.key)
        insertSubview(cap, belowSubview: bubble)
        cap.activate = { [weak self] in self?.activate(slot.key) }
        if slot.key == .globe { host?.connectGlobe(cap.makeButton()) }
        return (slot, cap)
      }
    }
    refresh()
    setNeedsLayout()
  }

  private func refresh() {
    for (slot, cap) in rows.joined() {
      cap.show(
        uppercase: shift != .off && plane == .letters, locked: shift == .locked,
        returnKey: returnKey, enabled: slot.key != .enter || returnEnabled)
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard bounds.width > 0 else { return }
    let compact = bounds.height < 190
    let side: CGFloat = 3
    let unit = (bounds.width - side * 2) / 10
    let gap: CGFloat = compact ? 7 : 11
    let pitch = (bounds.height - 4) / CGFloat(rows.count)
    for (index, row) in rows.enumerated() {
      let total = row.reduce(0) { $0 + $1.slot.width } * unit
      var x = (bounds.width - total) / 2
      for (slot, cap) in row {
        let width = slot.width * unit
        cap.frame =
          CGRect(
            x: x + 3 + slot.leading * unit, y: CGFloat(index) * pitch + gap / 2,
            width: width - 6 - (slot.leading + slot.trailing) * unit, height: pitch - gap
          ).integral
        cap.compact = compact
        x += width
      }
    }
  }

  // MARK: Touches

  private func cap(at point: CGPoint) -> KeyCap? {
    guard !rows.isEmpty else { return nil }
    let pitch = bounds.height / CGFloat(rows.count)
    let row = rows[min(rows.count - 1, max(0, Int(point.y / pitch)))]
    return row.map(\.cap).filter { $0.key != .gap }.min {
      abs(distance($0, point)) < abs(distance($1, point))
    }
  }
  private func distance(_ cap: KeyCap, _ point: CGPoint) -> CGFloat {
    max(cap.frame.minX - point.x, 0, point.x - cap.frame.maxX)
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
      guard let cap = cap(at: touch.location(in: self)), cap.key != .globe else { continue }
      // The next key commits the one still held down.
      for press in presses.values { commit(press) }
      let press = Press(cap)
      presses[touch] = press
      cap.isPressed = true
      host?.pressed()
      begin(press)
    }
  }

  private func begin(_ press: Press) {
    switch press.cap.key {
    case .text:
      point(at: press.cap)
      press.timer = after(0.42) { [weak self, weak press] in
        guard let self, let press else { return }
        self.showAccents(press)
      }
    case .delete:
      host?.delete(word: false)
      press.timer = after(0.42) { [weak self, weak press] in
        guard let self, let press else { return }
        press.timer = self.every(0.1) { [weak self, weak press] in
          guard let press else { return }
          press.repeats += 1
          // Speed up to whole words, as the system keyboard does.
          if press.repeats <= 18 {
            self?.host?.delete(word: false)
          } else if press.repeats % 3 == 0 {
            self?.host?.delete(word: true)
          }
        }
      }
    case .space:
      press.timer = after(0.38) { [weak self, weak press] in
        guard let self, let press else { return }
        press.mode = .cursor(.nan)
        self.host?.pressed()
        UIView.animate(withDuration: 0.18) { self.setLegends(visible: false) }
      }
    case .shift:
      let now = CACurrentMediaTime()
      if shift == .locked {
        shift = .off
      } else if now - shiftTap < 0.32 {
        shift = .locked
      } else {
        shift = shift == .on ? .off : .on
      }
      automatic = false
      shiftTap = now
      shiftHeld = shift == .on
      shiftUsed = false
      refresh()
    case .plane(let next):
      press.mode = .done
      plane = next
      rebuild()
    case .enter, .globe, .gap: break
    }
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
      guard let press = presses[touch] else { continue }
      let location = touch.location(in: self)
      switch press.mode {
      case .cursor(let last):
        if last.isNaN {
          press.mode = .cursor(location.x)
          continue
        }
        let step: CGFloat = 9
        let moved = Int((location.x - last) / step)
        guard moved != 0 else { continue }
        host?.moveCursor(by: moved)
        press.mode = .cursor(last + CGFloat(moved) * step)
      case .accents:
        press.mode = .accents(bubble.select(at: convert(location, to: bubble)))
      case .key:
        // Sliding to a neighbor corrects a near miss before letting go.
        guard press.cap.key.letter != nil, let next = cap(at: location), next !== press.cap,
          next.key.letter != nil
        else { continue }
        press.timer?.invalidate()
        press.cap.isPressed = false
        press.cap = next
        next.isPressed = true
        begin(press)
      case .done: break
      }
    }
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
      guard let press = presses.removeValue(forKey: touch) else { continue }
      commit(press)
      finish(press)
    }
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
      guard let press = presses.removeValue(forKey: touch) else { continue }
      finish(press)
    }
  }

  private func finish(_ press: Press) {
    press.timer?.invalidate()
    press.timer = nil
    press.cap.isPressed = false
    if case .cursor = press.mode {
      UIView.animate(withDuration: 0.18) { self.setLegends(visible: true) }
    }
    if press.cap.key == .shift {
      shiftHeld = false
      if shiftUsed && shift == .on {
        shift = .off
        refresh()
      }
    }
    if !presses.values.contains(where: { $0.cap.key.letter != nil }) { bubble.isHidden = true }
  }

  private func commit(_ press: Press) {
    switch (press.cap.key, press.mode) {
    case (_, .done), (_, .cursor), (.shift, _), (.delete, _): return
    case (.text(let value), .accents(let index)):
      enter(bubble.choice(index) ?? value)
    case (.text(let value), _): enter(cased(value))
    case (.space, _): space()
    case (.enter, _): if returnEnabled { host?.type("\n") }
    default: return
    }
    press.timer?.invalidate()
    press.mode = .done
    press.cap.isPressed = false
  }

  private func cased(_ value: String) -> String {
    shift != .off && plane == .letters ? value.uppercased() : value
  }

  private func enter(_ value: String) {
    spaceTap = 0
    shiftUsed = true
    if shift == .on && !shiftHeld {
      shift = .off
      automatic = true
      refresh()
    }
    host?.type(value)
    if value == "'" && plane != .letters && type != .numbersAndPunctuation {
      plane = .letters
      rebuild()
    }
  }

  private func space() {
    let now = CACurrentMediaTime()
    let quick = now - spaceTap < 0.7
    spaceTap = quick ? 0 : now
    if plane == .numbers || plane == .symbols, type != .numbersAndPunctuation {
      plane = .letters
      rebuild()
    }
    host?.space(afterSpace: quick)
  }

  // VoiceOver and Switch Control press keys without touches.
  private func activate(_ key: Key) {
    switch key {
    case .text(let value): enter(cased(value))
    case .space: space()
    case .enter: if returnEnabled { host?.type("\n") }
    case .delete: host?.delete(word: false)
    case .shift:
      shift = shift == .off ? .on : .off
      automatic = false
      refresh()
    case .plane(let next):
      plane = next
      rebuild()
    case .globe, .gap: break
    }
  }

  private func after(_ delay: Double, _ action: @escaping @MainActor () -> Void) -> Timer {
    timer(delay, repeats: false, action)
  }
  private func every(_ delay: Double, _ action: @escaping @MainActor () -> Void) -> Timer {
    timer(delay, repeats: true, action)
  }
  private func timer(
    _ delay: Double, repeats: Bool, _ action: @escaping @MainActor () -> Void
  ) -> Timer {
    let timer = Timer(timeInterval: delay, repeats: repeats) { _ in
      MainActor.assumeIsolated { action() }
    }
    RunLoop.main.add(timer, forMode: .common)
    return timer
  }

  private func setLegends(visible: Bool) {
    for (_, cap) in rows.joined() { cap.legendAlpha = visible ? 1 : 0 }
  }

  // MARK: Bubbles

  private static let accents: [String: String] = [
    "a": "àáâäæãåā", "c": "çćč", "e": "èéêëēėę", "i": "îïíīįì", "l": "ł", "n": "ñń",
    "o": "ôöòóœøōõ", "s": "ßśš", "u": "ûüùúū", "y": "ÿ", "z": "žźż", "-": "–—•", "/": "\\",
    "$": "€£¥₩₽₹¢", "&": "§", "\"": "“”„«»", ".": "…", "?": "¿", "!": "¡", "'": "‘’`", "%": "‰",
    "=": "≠≈", "0": "°",
  ]

  private func point(at cap: KeyCap) {
    guard let value = cap.key.letter, plane != .pad else { return }
    bubble.show([cased(value)], above: cap.frame, in: bounds, compact: cap.compact)
  }

  private func showAccents(_ press: Press) {
    guard let value = press.cap.key.letter, let extra = Self.accents[value] else { return }
    let choices = ([value] + extra.map(String.init)).map(cased)
    bubble.show(choices, above: press.cap.frame, in: bounds, compact: press.cap.compact)
    press.mode = .accents(0)
    host?.pressed()
  }
}

// MARK: Keys

extension UIColor {
  fileprivate static let letterKey = UIColor {
    $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.24) : .white
  }
  fileprivate static let actionKey = UIColor {
    $0.userInterfaceStyle == .dark
      ? UIColor(white: 1, alpha: 0.11) : UIColor(red: 0.78, green: 0.79, blue: 0.82, alpha: 1)
  }
  fileprivate static let heldLetter = UIColor {
    $0.userInterfaceStyle == .dark
      ? UIColor(white: 1, alpha: 0.12) : UIColor(red: 0.78, green: 0.79, blue: 0.82, alpha: 1)
  }
  fileprivate static let heldAction = UIColor {
    $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.28) : .white
  }
  fileprivate static let silverKey = UIColor {
    $0.userInterfaceStyle == .dark ? UIColor(white: 0.94, alpha: 1) : UIColor(white: 0.1, alpha: 1)
  }
  fileprivate static let silverInk = UIColor { $0.userInterfaceStyle == .dark ? .black : .white }
}

final class KeyCap: UIView {
  let key: Key
  var activate: (() -> Void)?
  var compact = false
  private let label = UILabel()
  private let image = UIImageView()
  private var silver = false
  private var enabled = true

  var isPressed = false { didSet { if oldValue != isPressed { paint() } } }
  var legendAlpha: CGFloat = 1 {
    didSet {
      label.alpha = legendAlpha
      image.alpha = legendAlpha
    }
  }

  init(_ key: Key) {
    self.key = key
    super.init(frame: .zero)
    isUserInteractionEnabled = false
    layer.cornerRadius = 8
    layer.cornerCurve = .continuous
    layer.shadowColor = UIColor.black.cgColor
    layer.shadowOffset = CGSize(width: 0, height: 1)
    layer.shadowRadius = 0
    layer.shadowOpacity = key == .gap ? 0 : 0.22
    label.textAlignment = .center
    label.adjustsFontSizeToFitWidth = true
    label.minimumScaleFactor = 0.6
    label.baselineAdjustment = .alignCenters
    image.contentMode = .center
    addSubview(label)
    addSubview(image)
    isHidden = key == .gap
    isAccessibilityElement = key != .gap
    accessibilityTraits = .keyboardKey
  }
  required init?(coder: NSCoder) { fatalError() }

  override func accessibilityActivate() -> Bool {
    activate?()
    return true
  }

  // The globe needs a real control, because the system draws its menu.
  func makeButton() -> UIButton {
    isUserInteractionEnabled = true
    let button = UIButton(type: .custom)
    button.frame = bounds
    button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(button)
    return button
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    label.frame = bounds.insetBy(dx: 2, dy: 0)
    image.frame = bounds
    layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 8).cgPath
  }

  func show(uppercase: Bool, locked: Bool, returnKey: UIReturnKeyType, enabled: Bool) {
    self.enabled = enabled
    silver = false
    switch key {
    case .text(let value):
      let text = uppercase ? value.uppercased() : value
      label.text = text
      label.font = .systemFont(ofSize: text == text.lowercased() && !uppercase ? 25 : 23)
      accessibilityLabel = text
    case .shift:
      symbol(locked ? "capslock.fill" : uppercase ? "shift.fill" : "shift")
      silver = uppercase
      accessibilityLabel = "Shift"
      accessibilityValue = locked ? "Caps lock" : uppercase ? "On" : "Off"
    case .delete:
      symbol("delete.left")
      accessibilityLabel = "Delete"
    case .plane(let plane):
      word(plane == .letters ? "ABC" : plane == .symbols ? "#+=" : "123")
      accessibilityLabel =
        plane == .letters ? "Letters" : plane == .symbols ? "Symbols" : "Numbers"
    case .globe:
      symbol("globe")
      accessibilityLabel = "Next keyboard"
    case .space:
      label.text = nil
      accessibilityLabel = "Space"
    case .enter:
      let name: String? =
        switch returnKey {
        case .go: "Go"
        case .search, .google, .yahoo: "Search"
        case .send: "Send"
        case .done: "Done"
        case .next: "Next"
        case .join: "Join"
        case .route: "Route"
        case .continue: "Continue"
        case .emergencyCall: "SOS"
        default: nil
        }
      if let name {
        word(name)
        silver = enabled
      } else {
        symbol("return")
      }
      accessibilityLabel = name ?? "Return"
    case .gap: break
    }
    paint()
  }

  private func word(_ text: String) {
    image.image = nil
    label.text = text
    label.font = .systemFont(ofSize: 16, weight: .medium)
  }

  private func symbol(_ name: String) {
    label.text = nil
    image.image = UIImage(
      systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17))
  }

  private func paint() {
    let plain: Bool =
      switch key {
      case .text, .space: true
      default: false
      }
    backgroundColor =
      silver
      ? (isPressed ? .heldAction : .silverKey)
      : isPressed ? (plain ? .heldLetter : .heldAction) : plain ? .letterKey : .actionKey
    let ink: UIColor = silver && !isPressed ? .silverInk : .label
    label.textColor = enabled ? ink : .tertiaryLabel
    image.tintColor = enabled ? ink : .tertiaryLabel
  }
}

// The enlarged letter above a finger, and the accents that fan out from it.
private final class Bubble: UIView {
  private let back = UIView()
  private let highlight = UIView()
  private var labels: [UILabel] = []
  private var choices: [String] = []
  private var cell = CGSize.zero
  private var reversed = false

  init() {
    super.init(frame: .zero)
    isUserInteractionEnabled = false
    isHidden = true
    isAccessibilityElement = false
    accessibilityElementsHidden = true
    backgroundColor = UIColor {
      $0.userInterfaceStyle == .dark ? UIColor(white: 0.36, alpha: 1) : .white
    }
    layer.cornerRadius = 13
    layer.cornerCurve = .continuous
    layer.shadowColor = UIColor.black.cgColor
    layer.shadowOpacity = 0.28
    layer.shadowRadius = 7
    layer.shadowOffset = CGSize(width: 0, height: 3)
    highlight.backgroundColor = .silverKey
    highlight.layer.cornerRadius = 9
    highlight.layer.cornerCurve = .continuous
    addSubview(highlight)
  }
  required init?(coder: NSCoder) { fatalError() }

  func choice(_ index: Int) -> String? { choices.indices.contains(index) ? choices[index] : nil }

  func show(_ choices: [String], above key: CGRect, in area: CGRect, compact: Bool) {
    self.choices = choices
    labels.forEach { $0.removeFromSuperview() }
    let single = choices.count == 1
    let inset: CGFloat = single ? 0 : 5
    cell = CGSize(
      width: single ? max(key.width + 16, 48) : min(38, (area.width - 20) / CGFloat(choices.count)),
      height: compact ? 42 : single ? 54 : 46)
    let size = CGSize(
      width: cell.width * CGFloat(choices.count) + inset * 2, height: cell.height + inset * 2)
    // Accents open toward the middle so the finger starts on the plain letter.
    reversed = !single && key.midX > area.midX
    let wanted =
      single
      ? key.midX - size.width / 2
      : reversed
        ? key.midX + cell.width / 2 + inset - size.width : key.midX - cell.width / 2 - inset
    frame = CGRect(
      x: min(max(2, wanted), area.width - size.width - 2), y: key.minY - size.height - 5,
      width: size.width, height: size.height)
    layer.shadowPath =
      UIBezierPath(roundedRect: bounds, cornerRadius: layer.cornerRadius).cgPath
    labels = choices.enumerated().map { index, text in
      let label = UILabel(frame: cellFrame(index).offsetBy(dx: inset, dy: inset))
      label.text = text
      label.font = .systemFont(ofSize: single ? 33 : 23)
      label.textAlignment = .center
      addSubview(label)
      return label
    }
    highlight.isHidden = single
    isHidden = false
    mark(0)
  }

  private func cellFrame(_ index: Int) -> CGRect {
    let place = reversed ? choices.count - 1 - index : index
    return CGRect(
      x: CGFloat(place) * cell.width, y: 0, width: cell.width, height: cell.height)
  }

  func select(at point: CGPoint) -> Int {
    let place = min(choices.count - 1, max(0, Int((point.x - 5) / max(1, cell.width))))
    let index = reversed ? choices.count - 1 - place : place
    mark(index)
    return index
  }

  private func mark(_ index: Int) {
    guard choices.count > 1 else {
      labels.first?.textColor = .label
      return
    }
    highlight.frame = cellFrame(index).offsetBy(dx: 5, dy: 5)
    for (i, label) in labels.enumerated() { label.textColor = i == index ? .silverInk : .label }
  }
}

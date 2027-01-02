import SwiftUI

// Lay out the newest words with TextKit. Words already on screen glide to their
// new place and only the new tail is staggered in, as on the Mac.
struct LiveCaption: UIViewRepresentable {
  let draft: String
  var placeholder = "Listening…"
  var size: CGFloat = 20
  var lines = 2
  var centered = true
  var ink: UIColor = .label
  @Environment(\.accessibilityReduceMotion) private var reduced

  func makeUIView(context: Context) -> CaptionView { CaptionView() }
  func updateUIView(_ view: CaptionView, context: Context) {
    view.style(size: size, lines: lines, centered: centered, ink: ink)
    view.update(draft, placeholder: placeholder, reduced: reduced)
  }
}

@MainActor final class CaptionView: UIView {
  private var font = UIFont.systemFont(ofSize: 20, weight: .medium)
  private var lines = 2
  private var centered = true
  private var ink = UIColor.label
  private var words: [CATextLayer] = []
  private var text = ""
  private var placeholder = ""
  private var reduced = false
  private var laidOutWidth: CGFloat = 0

  init() {
    super.init(frame: .zero)
    backgroundColor = .clear
    isUserInteractionEnabled = false
    clipsToBounds = true
    isAccessibilityElement = true
    accessibilityTraits = [.staticText, .updatesFrequently]
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: CaptionView, _) in
      view.arrange(animated: false)
    }
  }
  required init?(coder: NSCoder) { fatalError() }

  func style(size: CGFloat, lines: Int, centered: Bool, ink: UIColor) {
    self.lines = lines
    self.centered = centered
    self.ink = ink
    if font.pointSize != size { font = .systemFont(ofSize: size, weight: .medium) }
  }

  func update(_ draft: String, placeholder: String, reduced: Bool) {
    guard draft != text || placeholder != self.placeholder || reduced != self.reduced else {
      return
    }
    let grew = draft != text && !draft.isEmpty
    text = draft
    self.placeholder = placeholder
    self.reduced = reduced
    arrange(animated: grew && !reduced)
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if bounds.width != laidOutWidth { arrange(animated: false) }
  }

  private func arrange(animated: Bool) {
    laidOutWidth = bounds.width
    let shown = text.isEmpty ? placeholder : text
    accessibilityLabel = shown
    guard bounds.width > 20 else { return }
    let storage = NSTextStorage(string: shown, attributes: [.font: font])
    let layout = NSLayoutManager()
    let container = NSTextContainer(size: CGSize(width: bounds.width - 2, height: 100_000))
    container.lineFragmentPadding = 0
    layout.addTextContainer(container)
    storage.addLayoutManager(layout)
    layout.ensureLayout(for: container)
    var fragments: [(range: NSRange, width: CGFloat)] = []
    layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) {
      _, used, _, glyphs, _ in
      fragments.append(
        (layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil), used.width))
    }
    let visible = fragments.suffix(lines)
    let pitch = ceil(font.lineHeight) + 2
    let top = (bounds.height - pitch * CGFloat(visible.count)) / 2
    let source = shown as NSString
    var parts: [(word: String, point: CGPoint)] = []
    for (row, line) in visible.enumerated() {
      let content = source.substring(with: line.range)
      for run in content.split(whereSeparator: \.isWhitespace) {
        let offset = line.range.location + run.startIndex.utf16Offset(in: content)
        let glyphs = layout.glyphRange(
          forCharacterRange: NSRange(location: offset, length: run.utf16.count),
          actualCharacterRange: nil)
        let rect = layout.boundingRect(forGlyphRange: glyphs, in: container)
        let indent = centered ? (bounds.width - line.width) / 2 : 0
        parts.append((String(run), CGPoint(x: indent + rect.minX, y: top + CGFloat(row) * pitch)))
      }
    }
    let color = ink.resolvedColor(with: traitCollection)
      .withAlphaComponent(text.isEmpty ? 0.55 : 1).cgColor
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    var pool = words
    words = []
    var delay = 0.0
    let now = CACurrentMediaTime()
    for (word, point) in parts {
      let match = pool.firstIndex {
        ($0.string as? String) == word && $0.fontSize == font.pointSize
      }
      let label = match.map { pool.remove(at: $0) } ?? CATextLayer()
      let from = label.presentation()?.position ?? label.position
      label.removeAllAnimations()
      if match == nil {
        label.string = word
        label.font = font
        label.fontSize = font.pointSize
        label.contentsScale = max(2, traitCollection.displayScale)
        label.anchorPoint = .zero
        let width = ceil((word as NSString).size(withAttributes: [.font: font]).width) + 2
        label.bounds = CGRect(x: 0, y: 0, width: width, height: pitch)
        layer.addSublayer(label)
      }
      label.foregroundColor = color
      label.position = point
      words.append(label)
      guard animated else { continue }
      if match == nil {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.beginTime = now + delay
        fade.fillMode = .backwards
        fade.duration = 0.15
        label.add(fade, forKey: "fade")
        let rise = CAKeyframeAnimation(keyPath: "position.y")
        rise.values = [point.y + 7, point.y - 0.65, point.y]
        rise.keyTimes = [0, 0.73, 1]
        rise.timingFunctions = [
          CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut),
        ]
        rise.duration = 0.29
        rise.beginTime = now + delay
        rise.fillMode = .backwards
        label.add(rise, forKey: "rise")
        delay = min(0.14, delay + 0.045)
      } else if from != point {
        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = from
        move.toValue = point
        move.duration = 0.18
        move.timingFunction = CAMediaTimingFunction(name: .easeOut)
        label.add(move, forKey: "move")
      }
    }
    for label in pool { label.removeFromSuperlayer() }
  }
}

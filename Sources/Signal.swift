import QuartzCore
import SwiftUI

// The Mac and iPhone apps draw the same bars with the same motion.
#if os(macOS)
  typealias PlatformView = NSView
  typealias PlatformViewRepresentable = NSViewRepresentable
#else
  typealias PlatformView = UIView
  typealias PlatformViewRepresentable = UIViewRepresentable
#endif

extension Color {
  #if os(macOS)
    static let recordRed = Color(nsColor: .systemRed)
  #else
    static let recordRed = Color(uiColor: .systemRed)
  #endif
}

// One view stays mounted through idle, recording and processing. Both sizes
// use the same monotonic start time so the highlights travel together.
struct Signal: PlatformViewRepresentable {
  let samples: [Double]
  let recording: Bool
  let processing: CFTimeInterval?
  var compact = false
  var discardTarget: Double? = nil
  // Distance between the first and last bar at full size.
  var span = 364.0
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @Environment(\.colorScheme) private var scheme
  #if os(macOS)
    func makeNSView(context: Context) -> SignalView { SignalView(compact: compact, span: span) }
    func updateNSView(_ view: SignalView, context: Context) { refresh(view) }
    static func dismantleNSView(_ view: SignalView, coordinator: ()) { view.stop() }
  #else
    func makeUIView(context: Context) -> SignalView { SignalView(compact: compact, span: span) }
    func updateUIView(_ view: SignalView, context: Context) { refresh(view) }
    static func dismantleUIView(_ view: SignalView, coordinator: ()) { view.stop() }
  #endif
  private func refresh(_ view: SignalView) {
    view.darkInk = !compact && scheme == .light
    view.update(
      samples, recording: recording, processing: processing, reduced: reduceMotion,
      discardTarget: discardTarget)
  }
}

@MainActor final class SignalView: PlatformView {
  private struct Bar {
    var x, y, height, alpha: Double
    func blended(with other: Bar, by amount: Double) -> Bar {
      func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * amount }
      return Bar(
        x: mix(x, other.x), y: mix(y, other.y),
        height: mix(height, other.height), alpha: mix(alpha, other.alpha))
    }
  }

  private let compact: Bool
  private let span: Double
  private let count: Int
  private var bars: [Bar] = []
  private var origin: [Bar] = []
  private var line: [Bar] = []
  private var lastSamples: [Double] = []
  private var live = false
  private var loopStart: Double?
  static let discardDuration = 0.51
  private var discardTarget: Double?
  private var transitionStart = 0.0
  private var duration = 0.0
  private var reduced = false
  private var link: CADisplayLink?
  private var strokes: [CALayer] = []

  var darkInk = false {
    didSet {
      guard oldValue != darkInk else { return }
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      for stroke in strokes {
        stroke.backgroundColor = CGColor(gray: darkInk ? 0.12 : 0.9, alpha: 1)
      }
      CATransaction.commit()
    }
  }

  init(compact: Bool, span: Double = 364) {
    self.compact = compact
    self.span = compact ? 56 : span
    count = compact ? 19 : 53
    super.init(frame: .zero)
    #if os(macOS)
      wantsLayer = true
    #else
      isUserInteractionEnabled = false
      backgroundColor = .clear
    #endif
    for _ in 0..<count {
      let stroke = CALayer()
      stroke.backgroundColor = CGColor(gray: 0.9, alpha: 1)
      stroke.cornerRadius = compact ? 1 : 1.5
      #if os(macOS)
        layer?.addSublayer(stroke)
      #else
        layer.addSublayer(stroke)
      #endif
      strokes.append(stroke)
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  #if os(macOS)
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  #else
    private let isFlipped = true
    // Core Animation drops the idle ripple while the app is in the background.
    override func didMoveToWindow() {
      super.didMoveToWindow()
      if window != nil { resumeRipple() }
    }
    func resumeRipple() {
      if rippling { beginRipple() }
    }
  #endif

  func update(
    _ samples: [Double], recording: Bool, processing: Double?, reduced: Bool, discardTarget: Double?
  ) {
    guard !samples.isEmpty,
      lastSamples != samples || recording != live || processing != loopStart
        || reduced != self.reduced || discardTarget != self.discardTarget
    else { return }
    let now = CACurrentMediaTime()
    let changingPhase =
      recording != live || processing != loopStart || discardTarget != self.discardTarget
    self.discardTarget = discardTarget
    lastSamples = samples
    live = recording
    loopStart = processing
    self.reduced = reduced
    if rippling {
      for i in bars.indices {
        if let height = strokes[i].presentation()?.bounds.height { bars[i].height = Double(height) }
        strokes[i].removeAnimation(forKey: "idle")
      }
      rippling = false
    }
    origin = bars
    transitionStart = now
    duration =
      reduced || origin.isEmpty ? 0 : changingPhase ? (processing == nil ? 0.22 : 0.30) : 0.085
    if discardTarget != nil && !reduced { duration = Self.discardDuration }
    let countIn = compact ? min(15, samples.count) : samples.count
    line = (0..<count).map { i in
      let u = Double(i) / Double(count - 1)
      let p = u * Double(countIn - 1)
      let lo = Int(p) + samples.count - countIn
      let sample =
        samples[lo] + (samples[min(lo + 1, samples.count - 1)] - samples[lo]) * (p - floor(p))
      let h =
        compact
        ? (recording ? 2 + 13 * sample : 2)
        : (recording ? 3 + 64 * sample : idleHeight(u, phase: 0))
      let a = recording ? 1 : compact ? 0.5 : 0.32 + 0.6 * sin(.pi * u)
      return Bar(x: (u - 0.5) * span, y: 0, height: h, alpha: a)
    }
    if origin.isEmpty { origin = line }
    tick()
    if !reduced && (duration > 0 || processing != nil) && link == nil {
      #if os(macOS)
        let clock = displayLink(target: self, selector: #selector(tick))
        if let screen = window?.screen { clock.preferredFrameRateRange = screen.cricketFrameRate }
      #else
        let clock = CADisplayLink(target: self, selector: #selector(tick))
        clock.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
      #endif
      clock.add(to: .main, forMode: .common)
      link = clock
    }
  }

  // Adjacent bars separate onto opposite sides of the loop. No bar has
  // to fly across the full width when the last microphone sample freezes.
  private func loop(_ i: Int, time: Double) -> Bar {
    let u = Double(i) / Double(count - 1)
    let a = Double.pi * (u - 0.5)
    let angle = i.isMultiple(of: 2) ? a : .pi - a
    let pulse = pow((1 + cos(angle - time * 4.6)) / 2, 6)
    let h = compact ? 2 + 2 * pulse : 4.5 + 9 * pulse
    return Bar(
      x: sin(angle) * (compact ? 20 : 86),
      y: sin(2 * angle) * (compact ? 5.5 : 26),
      height: h, alpha: 0.70 + 0.30 * pulse)
  }

  // Feed the last visible bars into the open bin from left to right.
  // The final part of each trajectory drops vertically through the rim.
  private func discarded(_ index: Int, time: Double, target: Double) -> Bar {
    let bar = origin[index]
    let delay = 0.05 + 0.41 * Double(index) / Double(count - 1)
    let t = min(1, max(0, (time - delay) / 0.54))
    let x = min(1, t / 0.80)
    let travel = x * x * (3 - 2 * x)
    let drop = max(0, (t - 0.80) / 0.20)
    let rise = 4.8 * sin(x * .pi * 0.70) - 7 * drop * drop
    return Bar(
      x: bar.x + (target - bar.x) * travel,
      y: isFlipped ? -rise : rise, height: bar.height * (1 - travel) + 2 * travel,
      alpha: bar.alpha * (1 - drop))
  }

  @objc private func tick() {
    let now = CACurrentMediaTime()
    let t = duration == 0 ? 1 : min(1, (now - transitionStart) / duration)
    let k = t * t * (3 - 2 * t)
    if bars.isEmpty { bars = line }
    for i in line.indices {
      if let discardTarget {
        bars[i] = discarded(i, time: t, target: discardTarget)
        continue
      }
      let target = loopStart.map { loop(i, time: reduced ? 0 : now - $0) } ?? line[i]
      bars[i] = origin[i].blended(with: target, by: k)
    }
    placeBars()
    if t >= 1 && (loopStart == nil || reduced) {
      stop()
      if !compact && !live && !reduced && discardTarget == nil { beginRipple() }
    }
  }

  // The compositor runs this loop without keeping the live display link awake.
  private var rippling = false

  private func idleHeight(_ u: Double, phase: Double) -> Double {
    let envelope = pow(max(0, sin(.pi * u)), 1.6)
    let swell = 15 + 7 * sin(5 * .pi * u - phase) + 4 * cos(11 * .pi * u + phase * 2)
    return 4 + envelope * swell
  }

  private func beginRipple() {
    rippling = true
    let start = CACurrentMediaTime()
    for (i, stroke) in strokes.enumerated() {
      let u = Double(i) / Double(count - 1)
      let ripple = CAKeyframeAnimation(keyPath: "bounds.size.height")
      ripple.values = (0...36).map { idleHeight(u, phase: Double($0) * .pi / 18) }
      ripple.duration = 4.8
      ripple.beginTime = start
      ripple.repeatCount = .infinity
      stroke.add(ripple, forKey: "idle")
    }
  }

  func stop() {
    link?.invalidate()
    link = nil
  }

  #if os(macOS)
    override func layout() {
      super.layout()
      placeBars()
    }
  #else
    override func layoutSubviews() {
      super.layoutSubviews()
      placeBars()
    }
  #endif

  // Reuse one tiny rounded layer per bar. Updating geometry avoids a new
  // accelerated drawing context on each frame.
  private func placeBars() {
    let width: CGFloat = compact ? 2 : 3
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for (i, bar) in bars.enumerated() {
      let stroke = strokes[i]
      stroke.bounds = CGRect(x: 0, y: 0, width: width, height: bar.height)
      stroke.position = CGPoint(x: bounds.midX + bar.x, y: bounds.midY + bar.y)
      stroke.opacity = Float(bar.alpha)
    }
    CATransaction.commit()
  }
}

#if os(macOS)
  extension NSScreen {
    var cricketFrameRate: CAFrameRateRange {
      let fps = Float(min(120, max(30, maximumFramesPerSecond)))
      return CAFrameRateRange(minimum: 30, maximum: fps, preferred: fps)
    }
  }
#endif

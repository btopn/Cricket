import SwiftUI

enum FloatMode: String, CaseIterable {
  case dot = "Dot"
  case auto = "Auto"
  case waveform = "Waveform"
}

// Use the same idle/recording rules for the panel and its previews.
extension FloatMode {
  func expanded(active: Bool) -> Bool { self == .waveform || (self == .auto && active) }

  var description: String {
    switch self {
    case .dot: "Stays a dot while recording."
    case .auto: "Expands from a dot to a waveform when recording starts."
    case .waveform: "Always shows the waveform."
    }
  }

  #if os(macOS)
    fileprivate static let levels: [CGFloat] = [
      3, 5, 9, 14, 11, 6, 4, 7, 12, 8, 4, 6, 10, 15, 12, 7, 4, 6, 3,
    ]

    // These static menu thumbnails need only a few strokes. Keep SwiftUI's
    // offscreen renderer out of launch and mode changes.
    var menuPreview: NSImage {
      NSImage(size: NSSize(width: 122, height: 18), flipped: false) { _ in
        func capsule(x: CGFloat, width: CGFloat, height: CGFloat, color: NSColor) {
          color.setFill()
          NSBezierPath(
            roundedRect: NSRect(x: x - width / 2, y: 9 - height / 2, width: width, height: height),
            xRadius: height / 2, yRadius: height / 2
          ).fill()
        }
        for active in [false, true] {
          let x: CGFloat = active ? 96 : 26
          let wide = expanded(active: active)
          let w: CGFloat = wide ? 52 : 12
          let h: CGFloat = wide ? 16 : 12
          capsule(x: x, width: w, height: h, color: .systemGray)
          capsule(x: x, width: w - 1.4, height: h - 1.4, color: .black)
          if wide {
            for (i, level) in FloatMode.levels.enumerated() {
              capsule(
                x: x + CGFloat(i - 9) * 2, width: 1.25, height: active ? level * 0.66 : 1.25,
                color: active ? .white : .lightGray)
            }
          } else {
            capsule(
              x: x, width: active ? 6 : 5, height: active ? 6 : 5, color: active ? .systemRed : .white
            )
          }
        }
        NSColor.secondaryLabelColor.setStroke()
        let arrow = NSBezierPath()
        arrow.move(to: NSPoint(x: 56, y: 9))
        arrow.line(to: NSPoint(x: 66, y: 9))
        arrow.move(to: NSPoint(x: 62, y: 13))
        arrow.line(to: NSPoint(x: 66, y: 9))
        arrow.line(to: NSPoint(x: 62, y: 5))
        arrow.stroke()
        return true
      }
    }
  #endif
}

struct ModeSample: View {
  let mode: FloatMode
  let active: Bool
  let phase: Double
  private func height(_ index: Int) -> CGFloat {
    guard active else { return 2 }
    let x = Double(index - 9)
    let wave = sin(x * 0.57 - phase) * 0.34 + sin(x * 0.93 + phase * 1.5) * 0.16
    return 3 + (0.5 + wave) * (14 - 0.13 * x * x)
  }
  private var wide: Bool { mode.expanded(active: active) }
  var body: some View {
    ZStack {
      Capsule().fill(Color(white: 0.34))
      Capsule().fill(Color(white: 0.045)).padding(0.8)
      if wide {
        HStack(spacing: 1) {
          ForEach(0..<19, id: \.self) { index in
            Capsule().frame(width: 2, height: height(index))
          }
        }.opacity(active ? 1 : 0.5)
      } else {
        Circle().fill(active ? Color.recordRed : Color(white: 0.91)).frame(
          width: active ? 9 + sin(phase) : 7)
      }
    }.foregroundStyle(Color(white: 0.91))
      .frame(width: wide ? 80 : 18, height: wide ? 24 : 18)
      .frame(width: 80, height: 24)
      .accessibilityHidden(true)
  }
}

struct BinIcon: View {
  let open: Bool
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    ZStack {
      Path { p in
        p.move(to: CGPoint(x: 2.5, y: 5.5))
        p.addLine(to: CGPoint(x: 3.2, y: 13.5))
        p.addQuadCurve(to: CGPoint(x: 5, y: 15), control: CGPoint(x: 3.3, y: 15))
        p.addLine(to: CGPoint(x: 11, y: 15))
        p.addQuadCurve(to: CGPoint(x: 12.8, y: 13.5), control: CGPoint(x: 12.7, y: 15))
        p.addLine(to: CGPoint(x: 13.5, y: 5.5))
        for x in [6.3, 9.7] {
          p.move(to: CGPoint(x: x, y: 7))
          p.addLine(to: CGPoint(x: x, y: 12))
        }
      }.stroke(style: StrokeStyle(lineWidth: 1.35, lineCap: .round))
      ZStack(alignment: .bottom) {
        RoundedRectangle(cornerRadius: 1.25).stroke(lineWidth: 1.3).frame(width: 5, height: 2.5)
        Capsule().frame(width: 14, height: 1.5)
      }
      .rotationEffect(.degrees(open ? -23 : 0), anchor: .bottomLeading)
      .offset(y: open ? -5.25 : -4.5)
    }.frame(width: 16, height: 16)
      .scaleEffect(0.90)
      .offset(y: open ? 1.65 : -0.5)
      .foregroundStyle(Color(white: 0.77))
      .animation(reduced ? nil : .spring(duration: 0.20, bounce: 0.12), value: open)
  }
}

#if os(macOS)
struct ModeOptions: View {
  @Binding var selection: FloatMode
  let close: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var hover: FloatMode?

  var body: some View {
    VStack(spacing: 3) {
      HStack(spacing: 12) {
        Spacer()
        Text("Idle").frame(width: 80)
        Text("Recording").frame(width: 80)
      }.font(.caption.weight(.medium)).foregroundStyle(.secondary)
        .padding(.horizontal, 10).padding(.vertical, 5)
      ForEach(FloatMode.allCases, id: \.self) { mode in
        Button {
          selection = mode
          close()
        } label: {
          HStack(spacing: 12) {
            HStack(spacing: 6) {
              Image(systemName: "checkmark").font(.caption.bold()).opacity(
                selection == mode ? 1 : 0)
              Text(mode.rawValue).font(.callout.weight(.medium))
            }
            Spacer(minLength: 0)
            ModeSample(mode: mode, active: false, phase: 0)
            TimelineView(.animation(paused: reduced)) { context in
              let time = context.date.timeIntervalSinceReferenceDate
              ModeSample(mode: mode, active: true, phase: reduced ? 0 : time * 4)
            }
          }.padding(.horizontal, 10).frame(height: 42)
            .background(
              .primary.opacity(hover == mode ? 0.14 : selection == mode ? 0.09 : 0),
              in: RoundedRectangle(cornerRadius: 10)
            )
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
          .onHover { inside in hover = inside ? mode : nil }
          .accessibilityLabel(mode.rawValue).accessibilityHint(mode.description)
          .accessibilityAddTraits(selection == mode ? .isSelected : [])
      }
    }.frame(width: 314).padding(8)
      .foregroundStyle(.primary)
  }
}

struct ModeSelector: View {
  @Binding var selection: FloatMode
  var dashboard = false
  @State private var showing = false

  var body: some View {
    Button {
      showing.toggle()
    } label: {
      if dashboard {
        label.contentShape(Rectangle())
      } else {
        label.padding(.horizontal, 12).controlSurface()
      }
    }.buttonStyle(.plain).help("Preview floating controls")
      .accessibilityLabel("Floating Control").accessibilityValue(selection.rawValue)
      .panelTip(isPresented: $showing, width: 330) {
        ModeOptions(selection: $selection) { showing = false }
      }
  }

  private var label: some View {
    HStack(spacing: 6) {
      if dashboard { Image(systemName: selection == .dot ? "circle.fill" : "waveform") }
      Text(selection.rawValue)
      Image(systemName: "chevron.down").font(.caption2)
    }.frame(height: 30)
  }
}

private enum Pill {
  static let size = NSSize(width: 124, height: 32)
  static let button: CGFloat = 30
  static let inset: CGFloat = 2
  static let binCenter = inset + button / 2
  static let binOffset = binCenter - size.width / 2
  static let interactiveWidth = size.width - 6
}

struct HUD: View {
  @ObservedObject var app: App
  @State private var overBin = false
  @State private var overStop = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  private var discarding: Bool { app.discardPhase != .idle }
  private var showBin: Bool { app.recording || discarding }

  var body: some View {
    GeometryReader { geo in
      let width = geo.size.width
      let reveal = min(1, max(0, (width - 18) / 44))
      let controls = min(1, max(0, (width - 92) / 30))
      let idleOffset = showBin ? 0.0 : controls
      ZStack {
        if #available(macOS 26, *) {
          Capsule().fill(
            LinearGradient(
              colors: [Color(white: 0.07).opacity(0.62), .black.opacity(0.84)],
              startPoint: .top, endPoint: .bottom)
          )
          .glassEffect(.regular.tint(.black.opacity(0.94)), in: Capsule())
        } else {
          Capsule().fill(Color(white: 0.045))
        }
        Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.8)
        Signal(
          samples: app.samples, recording: app.recording, processing: app.processingSince,
          compact: true, discardTarget: discarding ? Pill.binOffset : nil
        )
        .frame(width: Pill.size.width, height: Pill.size.height)
        .scaleEffect(0.23 + 0.77 * reveal)
        .scaleEffect(x: 1 + idleOffset * 0.32, y: 1)
        .offset(x: -12 * idleOffset)
        .animation(reduced ? nil : .smooth(duration: 0.18), value: showBin)
        .frame(width: width, height: geo.size.height)
        .opacity(app.processingSince != nil ? 1 : reveal).allowsHitTesting(false)
        .accessibilityHidden(true)
        Circle()
          .fill(
            (app.recording && app.mode == .dot) || (app.hovered && !app.recording && !app.busy)
              ? Color(nsColor: .systemRed) : Color(white: 0.91)
          )
          .frame(width: 7, height: 7)
          .scaleEffect(
            app.recording && app.mode == .dot ? 1.2 + (reduced ? 0 : app.level * 0.45) : 1
          )
          .animation(reduced ? nil : .smooth(duration: 0.1), value: app.level)
          .opacity(app.processingSince == nil ? 1 - reveal : 0)
        if controls > 0 {
          HStack(spacing: 0) {
            if showBin {
              Button {
                app.finish(cancel: true)
              } label: {
                BinIcon(open: app.discardPhase == .collecting || (app.recording && overBin))
                  .frame(width: Pill.button, height: Pill.button).contentShape(Rectangle())
              }.accessibilityLabel("Discard recording")
                .onHover { overBin = $0 }
                .onDisappear { overBin = false }
            }
            Spacer()
            Button {
              app.toggle()
            } label: {
              ZStack {
                if showBin {
                  Image(systemName: "stop.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(
                      app.recording && overStop ? Color(nsColor: .systemRed) : Color(white: 0.92))
                } else {
                  Circle().strokeBorder(Color(white: 0.92), lineWidth: 1.7).frame(
                    width: 16, height: 16)
                  Circle().fill(
                    overStop && !app.busy ? Color(nsColor: .systemRed) : Color(white: 0.92)
                  )
                  .frame(width: 8, height: 8)
                }
              }
              .animation(reduced ? nil : .easeOut(duration: 0.10), value: overStop)
              .frame(width: Pill.button, height: Pill.button).contentShape(Rectangle())
            }.accessibilityLabel(app.recording ? "Finish dictation" : "Start dictation")
              .onHover { overStop = $0 }
              .onDisappear { overStop = false }
              .disabled(app.busy)
              .opacity(discarding ? 0 : 1)
              .animation(reduced ? nil : .easeOut(duration: 0.12), value: discarding)
          }.padding(.horizontal, Pill.inset).buttonStyle(.plain)
            .opacity(controls).allowsHitTesting(app.hovered && !discarding)
        }
      }.frame(width: width, height: geo.size.height).clipShape(Capsule())
    }.foregroundStyle(Color(white: 0.9))
      .environment(\.colorScheme, .dark)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(app.recording ? "Finish dictation" : "Start dictation")
      .accessibilityAction { app.toggle() }
  }
}

private final class ControlHost: NSHostingView<HUD> {
  private var tracking: NSTrackingArea?
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    guard tracking == nil else { return }
    let area = NSTrackingArea(
      rect: .zero,
      options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect, .enabledDuringMouseDrag],
      owner: self, userInfo: nil)
    addTrackingArea(area)
    tracking = area
  }
  override func mouseEntered(with event: NSEvent) { (window as? FloatingPanel)?.hover(true) }
  override func mouseExited(with event: NSEvent) { (window as? FloatingPanel)?.hover(false) }
}

// Drag in screen coordinates so moving the panel never changes the gesture's origin.
@MainActor final class FloatingPanel: NSPanel {
  weak var owner: App?
  private var resize: CADisplayLink?
  private var resizeStart = 0.0
  private var lastTick = 0.0
  private var position = NSSize.zero
  private var velocity = NSSize.zero
  private var pivot = NSPoint.zero
  private var limits = NSRect.zero
  private var destination = NSRect.zero
  private var exitDelay: Task<Void, Never>?
  private var start: NSPoint?
  private var anchor = NSPoint.zero
  private var moved = false
  private var pressedBin = false
  private var center: NSPoint?
  private let positionKey = "floatingCenter"

  init(owner: App) {
    self.owner = owner
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 24, height: 24),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    hasShadow = false
    isOpaque = false
    backgroundColor = .clear
    level = .floating
    hidesOnDeactivate = false
    isFloatingPanel = true
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    let host = ControlHost(rootView: HUD(app: owner))
    host.sizingOptions = []
    contentView = host
    if let saved = UserDefaults.standard.string(forKey: positionKey) {
      center = NSPointFromString(saved)
    }
    refresh()
  }

  static func placement(center: NSPoint, size: NSSize, screen: NSRect) -> NSRect {
    NSRect(
      x: min(max(center.x - size.width / 2, screen.minX), screen.maxX - size.width),
      y: min(max(center.y - size.height / 2, screen.minY), screen.maxY - size.height),
      width: size.width, height: size.height)
  }

  func hover(_ inside: Bool) {
    exitDelay?.cancel()
    if inside {
      guard owner?.hovered == false else { return }
      owner?.hovered = true
      refresh(animated: true)
    } else {
      exitDelay = Task { [weak self] in
        try? await Task.sleep(for: .milliseconds(48))
        guard !Task.isCancelled, let self, self.start == nil,
          !self.frame.contains(NSEvent.mouseLocation)
        else { return }
        self.owner?.hovered = false
        self.refresh(animated: true)
      }
    }
  }

  func refresh(animated: Bool = false) {
    guard let owner, let main = NSScreen.main else { return }
    let size =
      owner.hovered || owner.discardPhase != .idle
      ? Pill.size
      : owner.expanded ? NSSize(width: 80, height: 24) : NSSize(width: 18, height: 18)
    let point = center ?? NSPoint(x: main.visibleFrame.midX, y: main.visibleFrame.minY + 50)
    let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? main
    let proposed =
      screen.frame.contains(point)
      ? point : NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.minY + 50)
    if center == nil { center = proposed }
    let target = Self.placement(center: proposed, size: size, screen: screen.visibleFrame)
    guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, isVisible else {
      stopResize()
      if frame != target { setFrame(target, display: true) }
      return
    }
    if resize != nil && destination == target { return }
    pivot = proposed
    limits = screen.visibleFrame
    destination = target
    resizeStart = CACurrentMediaTime()
    // Retarget a moving spring without discarding its velocity.
    guard resize == nil, frame != target else { return }
    position = frame.size
    velocity = .zero
    lastTick = resizeStart
    let link = screen.displayLink(target: self, selector: #selector(resizeFrame))
    link.preferredFrameRateRange = screen.cricketFrameRate
    resize = link
    link.add(to: .main, forMode: .common)
  }

  private func stopResize() {
    resize?.invalidate()
    resize = nil
  }

  @objc private func resizeFrame() {
    let now = CACurrentMediaTime()
    let dt = now - lastTick
    lastTick = now
    if now - resizeStart >= 0.36 {
      stopResize()
      setFrame(destination, display: true)
      return
    }
    // Exact damped oscillator step, independent of refresh rate and window rounding.
    func advance(
      _ x: CGFloat, _ v: inout CGFloat, to target: CGFloat,
      frequency: CGFloat, damping: CGFloat
    ) -> CGFloat {
      let offset = x - target
      let a = frequency * damping
      let b = frequency * sqrt(1 - damping * damping)
      let c = cos(b * dt)
      let s = sin(b * dt) / b
      let decay = exp(-a * dt)
      let next = target + decay * (offset * c + (v + a * offset) * s)
      v = decay * (v * c - (a * v + frequency * frequency * offset) * s)
      return next
    }
    position.width = advance(
      position.width, &velocity.width, to: destination.width,
      frequency: 23, damping: destination.width == 18 ? 0.87 : 0.74)
    position.height = advance(
      position.height, &velocity.height, to: destination.height,
      frequency: 28, damping: 0.68)
    let size = NSSize(width: max(18, position.width), height: max(18, position.height))
    let rect = Self.placement(center: pivot, size: size, screen: limits)
    setFrame(rect, display: true)
  }

  override func sendEvent(_ event: NSEvent) {
    guard let owner else { return }
    switch event.type {
    case .rightMouseDown,
      .leftMouseDown where event.modifierFlags.contains(.control):
      if let view = contentView {
        NSMenu.popUpContextMenu(owner.floatingMenu(), with: event, for: view)
      }
      return
    case .leftMouseDown:
      // Resolve clicks on mouse-up so a drag starting on either button is safe.
      pressedBin =
        owner.recording && owner.hovered && frame.width >= Pill.interactiveWidth
        && event.locationInWindow.x <= Pill.inset + Pill.button
      start = convertPoint(toScreen: event.locationInWindow)
      anchor = NSPoint(x: frame.midX, y: frame.midY)
      moved = false
      return
    case .leftMouseDragged where start != nil:
      guard let start else { return }
      let mouse = convertPoint(toScreen: event.locationInWindow)
      let dx = mouse.x - start.x
      let dy = mouse.y - start.y
      if moved || hypot(dx, dy) > 3 {
        moved = true
        center = NSPoint(x: anchor.x + dx, y: anchor.y + dy)
        refresh()
      }
      return
    case .leftMouseUp where start != nil:
      start = nil
      if moved {
        let saved = NSPoint(x: frame.midX, y: frame.midY)
        center = saved
        UserDefaults.standard.set(NSStringFromPoint(saved), forKey: positionKey)
      } else if pressedBin {
        if owner.recording && event.locationInWindow.x <= Pill.inset + Pill.button
          && frame.contains(convertPoint(toScreen: event.locationInWindow))
        {
          owner.finish(cancel: true)
        }
      } else if owner.discardPhase == .idle {
        owner.toggle()
      }
      refresh(animated: true)
      if !frame.contains(NSEvent.mouseLocation) { hover(false) }
      return
    default: super.sendEvent(event)
    }
  }
}
#endif

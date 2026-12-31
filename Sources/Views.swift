import AVFoundation
import SwiftUI

enum Brand {
  static func mark() -> NSImage { logo }
  private static let logo: NSImage = {
    let image =
      NSImage(contentsOf: Bundle.main.resourceURL!.appendingPathComponent("Mark.png")) ?? NSImage()
    image.size = NSSize(width: 20, height: 16)
    image.isTemplate = true
    return image
  }()
}

struct MenuHeader: View {
  // The status item lives as long as the app. Avoid subscribing to audio levels here.
  let pack: String
  let language: String
  let shortcut: String?
  init(app: App) {
    pack = app.pack
    language = app.language
    shortcut = app.shortcutReady ? app.shortcut.label : nil
  }
  var body: some View {
    HStack(spacing: 10) {
      Image(nsImage: Brand.mark()).resizable().frame(width: 27, height: 22)
      VStack(alignment: .leading, spacing: 3) {
        Text("Cricket").font(.system(size: 15, weight: .semibold))
        Text(
          (pack.isEmpty
            ? "TinyASR" : URL(fileURLWithPath: pack).deletingPathExtension().lastPathComponent)
            + " · " + SpeechPack.name(language)
        )
        .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
      }
      Spacer(minLength: 4)
      if let shortcut {
        Text(shortcut).font(.system(size: 11, weight: .medium))
          .padding(.horizontal, 7).padding(.vertical, 4)
          .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
      }
    }.padding(.horizontal, 14).frame(width: 264, height: 60)
  }
}

private struct DictationButton: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .controlSurface().opacity(configuration.isPressed ? 0.85 : 1)
      .contentShape(Capsule())
      .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
  }
}

// Lay out one small caption with TextKit. Move the existing word layers and
// stagger only the new tail. Core Animation handles the motion between drafts.
private struct LiveCaption: NSViewRepresentable {
  let draft: String
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.colorScheme) private var scheme
  func makeNSView(context: Context) -> CaptionView { CaptionView(frame: .zero) }
  func updateNSView(_ view: CaptionView, context: Context) {
    view.update(draft, dark: scheme == .dark, reduced: reduced)
  }
}

@MainActor private final class CaptionView: NSView {
  private let font = NSFont.systemFont(ofSize: 15, weight: .medium)
  private var words: [CATextLayer] = []
  private var previous = ""
  private var dark: Bool?
  private var reduced = false

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = true
    setAccessibilityElement(true)
    setAccessibilityRole(.staticText)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func update(_ draft: String, dark: Bool, reduced: Bool) {
    guard draft != previous || dark != self.dark || reduced != self.reduced else { return }
    let animate = !reduced && !draft.isEmpty && draft != previous
    previous = draft
    self.dark = dark
    self.reduced = reduced
    let text = draft.isEmpty ? "Listening…" : draft
    setAccessibilityValue(text)
    let storage = NSTextStorage(string: text, attributes: [.font: font])
    let layout = NSLayoutManager()
    let container = NSTextContainer(size: NSSize(width: 366, height: 10000))
    container.lineFragmentPadding = 0
    layout.addTextContainer(container)
    storage.addLayoutManager(layout)
    layout.ensureLayout(for: container)
    var lines: [(NSRange, CGFloat)] = []
    layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) {
      _, used, _, glyphs, _ in
      lines.append(
        (layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil), used.width))
    }
    var parts: [(String, CGPoint)] = []
    for (row, line) in lines.suffix(2).reversed().enumerated() {
      let source = text as NSString
      let content = source.substring(with: line.0)
      for run in content.split(
        omittingEmptySubsequences: false, whereSeparator: { $0.isWhitespace })
      {
        guard !run.isEmpty else { continue }
        let offset = line.0.location + run.startIndex.utf16Offset(in: content)
        let range = NSRange(location: offset, length: run.utf16.count)
        let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        let rect = layout.boundingRect(forGlyphRange: glyphs, in: container)
        let y = lines.count == 1 ? 9.0 : CGFloat(row) * 20
        parts.append((String(run), CGPoint(x: (370 - line.1) / 2 + rect.minX, y: y)))
      }
    }
    // Reuse identical words from the beginning of the visible text, even
    // when the top line rolls away.
    parts.sort { $0.1.y == $1.1.y ? $0.1.x < $1.1.x : $0.1.y > $1.1.y }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    var pool = words
    words = []
    var delay = 0.0
    let now = CACurrentMediaTime()
    for (word, point) in parts {
      let match = pool.firstIndex { ($0.string as? String) == word }
      let label = match.map { pool.remove(at: $0) } ?? CATextLayer()
      let from = label.presentation()?.position ?? label.position
      label.removeAllAnimations()
      if match == nil {
        label.string = word
        label.font = font
        label.fontSize = font.pointSize
        label.contentsScale = window?.backingScaleFactor ?? 2
        label.anchorPoint = .zero
        let width = ceil((word as NSString).size(withAttributes: [.font: font]).width) + 2
        label.bounds = CGRect(x: 0, y: 0, width: width, height: 19)
        layer?.addSublayer(label)
      }
      label.foregroundColor = CGColor(gray: dark ? 0.94 : 0.12, alpha: draft.isEmpty ? 0.6 : 1)
      label.position = point
      words.append(label)
      guard animate else { continue }
      if match == nil {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.beginTime = now + delay
        fade.fillMode = .backwards
        fade.duration = 0.15
        label.add(fade, forKey: "fade")
        let rise = CAKeyframeAnimation(keyPath: "position.y")
        rise.values = [point.y - 7, point.y + 0.65, point.y]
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

struct Dashboard: View {
  @ObservedObject var app: App
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var denied = AVCaptureDevice.authorizationStatus(for: .audio) == .denied

  @State private var waitingForMic = false
  private var showingDraft: Bool { app.recording && app.livePreview }
  private var starting: Bool { app.busy && app.processingSince == nil && !app.recording }
  private var buttonLabel: String {
    if app.recording { return "Finish" }
    if app.busy && app.processingSince != nil {
      return app.rewriting ? "Rewriting…" : "Transcribing on Mac…"
    }
    return starting && waitingForMic ? "Starting microphone…" : "Start dictation"
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        Button {
          app.panel = .recents
        } label: {
          Image(systemName: "clock.arrow.circlepath").frame(width: 29, height: 32).contentShape(
            Rectangle())
        }
        .help("Recents").accessibilityLabel("Recents")
        Button {
          app.panel = .general
        } label: {
          Image(systemName: "slider.horizontal.3").frame(width: 29, height: 32).contentShape(
            Rectangle())
        }
        .help("Settings").accessibilityLabel("Settings").keyboardShortcut(",")
        Spacer()
        Image(nsImage: Brand.mark()).resizable().frame(width: 25, height: 20).padding(.trailing, 5)
        Text("Cricket").font(.system(size: 17, weight: .semibold)).tracking(-0.5)
      }.buttonStyle(.plain).font(.system(size: 15)).padding(.leading, 31).padding(.trailing, 10)
      Spacer(minLength: 3)
      ZStack {
        Signal(samples: app.samples, recording: app.recording, processing: app.processingSince)
          .frame(width: 372, height: 80).accessibilityHidden(true)
          .scaleEffect(x: 1, y: showingDraft ? 0.37 : 1)
          .offset(y: showingDraft ? -23 : 0)
        if showingDraft {
          LiveCaption(draft: app.draft)
            .frame(width: 370, height: 39)
            .offset(y: 18)
            .transition(.opacity)
        }
      }.frame(width: 372, height: 80)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: showingDraft)
      Spacer(minLength: 10)
      Button {
        app.toggle()
      } label: {
        HStack(spacing: 10) {
          if app.recording {
            RoundedRectangle(cornerRadius: 2).frame(width: 10, height: 10)
          }
          Text(buttonLabel).font(
            .system(size: 14, weight: .semibold)
          ).contentTransition(.opacity)
          if app.recording {
            Text(String(format: "%d:%02d", app.elapsed / 60, app.elapsed % 60)).monospacedDigit()
          } else if buttonLabel == "Start dictation" && app.shortcutReady {
            Text(app.shortcut.label).lineLimit(1).minimumScaleFactor(0.72).font(
              .system(size: 11, weight: .medium)
            ).foregroundStyle(
              .black.opacity(0.72)
            )
            .padding(.vertical, 4).padding(.horizontal, 7).background(
              .black.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
          }
        }.id(buttonLabel).transition(.opacity)
          .frame(width: 214, height: 40).foregroundStyle(.black)
          .animation(reduced ? nil : .easeInOut(duration: 0.16), value: buttonLabel)
      }.buttonStyle(DictationButton()).disabled(app.busy)
        .task(id: starting) {
          waitingForMic = false
          guard starting else { return }
          try? await Task.sleep(for: .milliseconds(180))
          if !Task.isCancelled { waitingForMic = true }
        }
      Group {
        if app.recording {
          HStack(spacing: 10) {
            if !app.typingHint.isEmpty {
              Text(app.typingHint)
              Text("·").foregroundStyle(.tertiary)
            }
            Button("Discard") { app.finish(cancel: true) }.buttonStyle(.plain)
          }
        } else if app.notice {
          Text(app.status).lineLimit(2).multilineTextAlignment(.center)
        } else if denied || (app.paste && !app.pasteAccess) {
          Button(denied ? "Allow microphone access…" : "Enable auto-paste…") {
            if denied { permissions("Microphone") } else { app.enablePasteAccess() }
          }.buttonStyle(.plain)
        } else if let file = app.installing {
          Text("Downloading " + file + "…")
        } else if !app.shortcutReady {
          Text("Keyboard shortcut unavailable")
        } else if app.rewrite {
          Text("Rewrite enabled")
        } else {
          Color.clear
        }
      }.font(.callout).foregroundStyle(.secondary).frame(height: 34).padding(.horizontal)
        .animation(reduced ? nil : .easeInOut(duration: 0.18), value: app.recording)
        .animation(reduced ? nil : .easeInOut(duration: 0.18), value: app.notice)
      Spacer(minLength: 4)
      Divider()
      HStack(spacing: 12) {
        Button {
          app.panel = .models
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "square.stack.3d.up")
            Text(
              app.pack.isEmpty
                ? "TinyASR"
                : URL(fileURLWithPath: app.pack).deletingPathExtension().lastPathComponent
            )
            .lineLimit(1)
            Image(systemName: "chevron.down").font(.caption2)
          }.frame(height: 31).contentShape(Rectangle())
        }.buttonStyle(.plain).help("Choose speech model")
        Spacer(minLength: 0)
        ModeSelector(selection: $app.mode, dashboard: true).fixedSize()
      }.font(.system(size: 12)).padding(.horizontal, 18).frame(height: 36)
    }.ignoresSafeArea(.container, edges: .vertical)
      .background(Color(nsColor: .cricketBackground)).panelTipHost().tint(.gray)
      .sheet(item: $app.panel) { page in
        PanelView(app: app, initial: page)
      }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in
        denied = AVCaptureDevice.authorizationStatus(for: .audio) == .denied
      }
  }

}

@MainActor func permissions(_ name: String) {
  NSWorkspace.shared.open(
    URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + name)!)
}

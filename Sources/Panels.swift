import SwiftUI

enum Panel: String, CaseIterable, Identifiable {
  case general = "General"
  case models = "Models"
  case commands = "Commands"
  case rewrite = "Rewrite"
  case recents = "Recents"
  var id: Self { self }
  var icon: String {
    switch self {
    case .general: "slider.horizontal.3"
    case .models: "square.stack.3d.up"
    case .commands: "command"
    case .rewrite: "wand.and.stars"
    case .recents: "clock.arrow.circlepath"
    }
  }
}

extension NSColor {
  static func neutral(dark: CGFloat, light: CGFloat) -> NSColor {
    NSColor(name: nil) { appearance in
      NSColor(
        white: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light, alpha: 1)
    }
  }
  static let cricketBackground = neutral(dark: 0.055, light: 0.955)
  static let cricketCard = neutral(dark: 0.105, light: 1)
}

struct SilverButton: ButtonStyle {
  static let height: CGFloat = 29
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 12, weight: .semibold))
      .padding(.horizontal, 13).frame(height: SilverButton.height)
      .controlSurface()
      .contentShape(Capsule()).opacity(configuration.isPressed ? 0.6 : 1)
  }
}

extension View {
  @ViewBuilder func controlSurface() -> some View {
    if #available(macOS 26, *) {
      self.foregroundStyle(.black)
        .glassEffect(.regular.tint(.white.opacity(0.94)).interactive(), in: Capsule())
        .overlay(
          Capsule().strokeBorder(.black.opacity(0.10), lineWidth: 0.75).allowsHitTesting(false))
    } else {
      self.foregroundStyle(.black).background(Color(white: 0.94), in: Capsule())
        .overlay(Capsule().strokeBorder(.black.opacity(0.12)))
    }
  }

  func surface(_ padding: CGFloat = 14) -> some View {
    self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(nsColor: .cricketCard), in: RoundedRectangle(cornerRadius: 15))
      .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.primary.opacity(0.07)))
  }

  func insetField() -> some View {
    self.textFieldStyle(.plain).padding(.horizontal, 11).padding(.vertical, 9)
      .background(
        Color(nsColor: .neutral(dark: 0.065, light: 0.965)), in: RoundedRectangle(cornerRadius: 9)
      )
      .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.11)))
  }
}

// Draw small menus inside the existing window. On macOS, creating a
// separate popover can allocate a large temporary graphics surface.
private struct PanelTip: PreferenceKey {
  let anchor: Anchor<CGRect>
  let showing: Binding<Bool>
  let width: CGFloat
  let trailing: Bool
  let content: AnyView

  static var defaultValue: PanelTip? { nil }
  static func reduce(value: inout PanelTip?, nextValue: () -> PanelTip?) {
    value = nextValue() ?? value
  }
}

extension View {
  func panelTip<Content: View>(
    isPresented: Binding<Bool>, width: CGFloat, trailing: Bool = true,
    @ViewBuilder content: @escaping () -> Content
  ) -> some View {
    anchorPreference(key: PanelTip.self, value: .bounds) { anchor in
      isPresented.wrappedValue
        ? PanelTip(
          anchor: anchor, showing: isPresented, width: width, trailing: trailing,
          content: AnyView(content()))
        : nil
    }
  }

  func panelTipHost() -> some View {
    modifier(PanelTipHost())
  }
}

private struct PanelTipHost: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduced
  func body(content: Content) -> some View {
    content.overlayPreferenceValue(PanelTip.self) { tip in
      GeometryReader { proxy in
        ZStack(alignment: .topLeading) {
          if let tip {
            let rect = proxy[tip.anchor]
            let above = rect.midY > proxy.size.height / 2
            let origin = tip.trailing ? rect.maxX - tip.width : rect.midX - tip.width / 2
            let left = min(max(12, origin), proxy.size.width - tip.width - 12)
            let edge = above ? rect.minY - 8 : rect.maxY + 8
            Button {
              tip.showing.wrappedValue = false
            } label: {
              Color.clear.contentShape(Rectangle())
            }.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("Dismiss")
            tip.content
              .frame(width: tip.width).fixedSize(horizontal: false, vertical: true)
              .background(Color(nsColor: .cricketCard))
              .clipShape(RoundedRectangle(cornerRadius: 14))
              .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.17)))
              .shadow(color: .black.opacity(0.45), radius: 9, y: 3)
              .frame(
                height: above ? edge : proxy.size.height - edge, alignment: above ? .bottom : .top
              )
              .offset(x: left, y: above ? 0 : edge)
              .transition(
                .opacity.combined(
                  with: .scale(
                    scale: 0.91,
                    anchor: UnitPoint(
                      x: (rect.midX - left) / tip.width, y: above ? 1 : 0)))
              )
              .zIndex(1)
              .onReceive(
                NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
              ) { _ in
                tip.showing.wrappedValue = false
              }
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(reduced ? nil : .easeOut(duration: 0.20), value: tip != nil)
      }
    }
  }
}

struct ChoiceMenu<Option: Hashable>: View {
  let title: String
  let options: [Option]
  @Binding var selection: Option
  let width: CGFloat
  let name: (Option) -> String
  var icon: ((Option) -> String)? = nil
  var visibleRows = 6
  @State private var showing = false
  @State private var hovered: Option?
  @State private var pending: Option?

  var body: some View {
    Button {
      showing.toggle()
    } label: {
      HStack(spacing: 6) {
        Text(name(selection)).lineLimit(1).truncationMode(.middle)
        Image(systemName: "chevron.down").font(.caption2)
      }.padding(.horizontal, 12).frame(height: 30).controlSurface().contentShape(Capsule())
    }.buttonStyle(.plain)
      .accessibilityLabel(title).accessibilityValue(name(selection))
      .panelTip(isPresented: $showing, width: width) {
        Group {
          if options.count > visibleRows {
            ScrollView { rows }.frame(height: CGFloat(visibleRows * 32 - 2))
          } else {
            rows
          }
        }.padding(6)
          .onDisappear {
            // Recoloring a fading menu creates a large temporary graphics allocation.
            if let pending, pending != selection { selection = pending }
            pending = nil
            hovered = nil
          }
      }
  }
  private var rows: some View {
    VStack(spacing: 2) {
      ForEach(options, id: \.self) { option in
        Button {
          pending = option
          showing = false
        } label: {
          HStack {
            if let icon { Image(systemName: icon(option)).frame(width: 16) }
            Text(name(option)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer()
            if selection == option { Image(systemName: "checkmark").font(.caption.bold()) }
          }
          .padding(.horizontal, 9).frame(height: 30)
          .background(
            .primary.opacity(hovered == option ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 8)
          )
          .contentShape(Rectangle())
        }.buttonStyle(.plain)
          .accessibilityLabel(name(option))
          .accessibilityAddTraits(selection == option ? .isSelected : [])
          .onHover { inside in hovered = inside ? option : nil }
      }
    }
  }
}

struct PanelView: View {
  @Namespace private var tabs
  @ObservedObject var app: App
  @State private var page: Panel
  @State private var clear = false
  @State private var changeProtection = false
  @State private var confirmUpgrade = false
  private let biometricWarning =
    "Only fingerprints currently enrolled on this Mac can unlock Recents. Adding or removing a fingerprint or erasing this Mac can permanently lock you out. There’s no password recovery. Clipboard copies, dates and earlier backups are outside this lock."
  @ObservedObject private var recents: Recents
  @State private var pending: Retention?
  @State private var copied: Int64?
  @State private var copyCount = 0
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduced
  init(app: App, initial: Panel) {
    self.app = app
    self.recents = app.recents
    _page = State(initialValue: initial)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 10) {
        Image(nsImage: Brand.mark()).resizable().frame(width: 29, height: 23)
        Text(page == .recents ? "Recents" : "Settings").font(.system(size: 21, weight: .semibold))
          .tracking(-0.55)
        Spacer()
        if page == .recents && recents.protected && !recents.locked && !recents.authenticating {
          Button {
            recents.lock()
          } label: {
            Image(systemName: "lock.fill").frame(width: 29, height: 29).controlSurface()
          }.buttonStyle(.plain).help("Lock now").accessibilityLabel("Lock Recents")
        }
        if page == .recents && !recents.entries.isEmpty && !recents.authenticating {
          Button("Clear all") { clear = true }.buttonStyle(SilverButton())
            .confirmationDialog(
              "Delete all dictations in Recents?", isPresented: $clear,
              titleVisibility: .visible
            ) {
              Button("Clear history", role: .destructive) { recents.clear() }
            }
        }
        if page != .recents {
          Link(destination: URL(string: "https://buymeacoffee.com/btopn")!) {
            HStack(spacing: 6) {
              Image(systemName: "cup.and.saucer.fill")
              Text("Buy Me a Coffee")
              Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold))
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12).frame(height: SilverButton.height)
            .background(.primary.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
            .contentShape(Capsule())
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Buy Me a Coffee")
          .help("Open buymeacoffee.com/btopn in your browser")
        }
        Button("Done") { dismiss() }.buttonStyle(SilverButton()).keyboardShortcut(
          .cancelAction)
      }.padding(.vertical, 20)
      if page != .recents {
        Group {
          if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 0) { tabStrip }
          } else {
            tabStrip
          }
        }.padding(.bottom, 14)
      }
      switch page {
      case .models: ModelLibrary(app: app)
      case .recents: history
      default:
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            switch page {
            case .general: general
            case .commands: commands
            case .rewrite: rewrite
            default: EmptyView()
            }
          }.padding(.bottom, 4)
        }
      }
    }.padding(.horizontal, 22).padding(.bottom, 20).frame(
      width: 554, height: 554, alignment: .topLeading
    )
    .background(Color(nsColor: .cricketBackground)).foregroundStyle(.primary).tint(
      Color(white: 0.55)
    )
    .scrollIndicators(.hidden)
    .panelTipHost()
    .toggleStyle(.switch)
  }

  private var tabStrip: some View {
    HStack(spacing: 3) {
      ForEach(Panel.allCases.dropLast()) { tab in
        Button {
          withAnimation(reduced ? nil : .spring(duration: 0.32, bounce: 0.16)) { page = tab }
        } label: {
          let label = HStack(spacing: 6) {
            Image(systemName: tab.icon)
            Text(tab.rawValue)
          }.font(.system(size: 12, weight: .medium)).frame(maxWidth: .infinity)
            .frame(height: 32).contentShape(Capsule())
          if page != tab {
            label.foregroundStyle(Color.primary.opacity(0.78))
          } else if #available(macOS 26, *) {
            label.controlSurface().glassEffectID("selection", in: tabs)
              .glassEffectTransition(.matchedGeometry)
          } else {
            label.foregroundStyle(.black).background {
              Color.clear.controlSurface().matchedGeometryEffect(id: "selection", in: tabs)
            }
          }
        }.buttonStyle(.plain).accessibilityAddTraits(page == tab ? .isSelected : [])
      }
    }.padding(4).background(Color.primary.opacity(0.08), in: Capsule())
  }

  private func small(_ text: String) -> some View {
    Text(text).font(.system(size: 12)).foregroundStyle(
      Color(nsColor: .neutral(dark: 0.67, light: 0.36))
    ).lineSpacing(2).fixedSize(
      horizontal: false, vertical: true)
  }

  private func setting(_ name: String, _ explanation: String, _ value: Binding<Bool>) -> some View {
    HStack(spacing: 18) {
      VStack(alignment: .leading, spacing: 4) {
        Text(name).font(.headline)
        small(explanation)
      }
      Spacer(minLength: 0)
      Toggle(name, isOn: value).labelsHidden().tint(Color(nsColor: .systemGreen))
    }
  }

  @ViewBuilder private var general: some View {
    VStack(alignment: .leading, spacing: 9) {
      ShortcutRecorder(app: app)
      Divider()
      HStack {
        Label("Floating Control", systemImage: "capsule").font(.headline)
        Spacer()
        ModeSelector(selection: $app.mode)
      }
      Divider()
      HStack {
        Label("Appearance", systemImage: "circle.lefthalf.filled").font(.headline)
        Spacer()
        ChoiceMenu(
          title: "Appearance", options: App.Theme.allCases, selection: $app.theme, width: 142,
          name: { $0.rawValue }, icon: { $0.icon })
      }
      Divider()
      HStack(spacing: 12) {
        Label(
          "Recording Sounds",
          systemImage: app.recordingSounds && app.cueVolume > 0 ? "speaker.wave.2" : "speaker.slash"
        )
        .font(.headline)
        Spacer()
        if app.recordingSounds {
          Slider(value: $app.cueVolume, in: 0...1) {
            Text("Recording sound volume")
          } onEditingChanged: { editing in
            if !editing { app.previewCue() }
          }
          .labelsHidden().controlSize(.small).frame(width: 116).tint(
            Color(nsColor: .neutral(dark: 0.85, light: 0.25))
          )
          Text(app.cueVolume, format: .percent.precision(.fractionLength(0)))
            .font(.caption.monospacedDigit()).frame(width: 36, alignment: .trailing)
            .foregroundStyle(.secondary)
        }
        Toggle("Recording Sounds", isOn: $app.recordingSounds).labelsHidden().tint(
          Color(nsColor: .systemGreen))
      }
    }.surface(12)
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("Live Preview").font(.headline)
        Spacer()
        Toggle("Live Preview", isOn: $app.livePreview).labelsHidden()
          .tint(Color(nsColor: .systemGreen))
          .disabled(app.recording || app.busy)
          .help("Show a draft in Cricket as you speak.")
      }
      Divider()
      HStack {
        Text("Auto-Paste").font(.headline)
        Spacer()
        Toggle("Auto-Paste", isOn: $app.paste).labelsHidden()
          .tint(Color(nsColor: .systemGreen)).help("Replaces your clipboard with the dictation")
          .disabled((app.recording || app.busy) && app.liveTyping && app.livePreview)
      }
      if app.livePreview && app.paste {
        Divider()
        HStack {
          Text("Type as You Speak").font(.headline)
          Spacer()
          Toggle("Type as You Speak", isOn: $app.liveTyping).labelsHidden()
            .tint(Color(nsColor: .systemGreen)).disabled(app.recording || app.busy)
            .help(
              "Click a text field before or during dictation to insert the full draft and keep typing there. Moving the cursor stops updates."
            )
        }
      }
      Divider()
      HStack {
        Text("Permissions").font(.headline)
        Spacer()
        Button {
          permissions("Microphone")
        } label: {
          Label("Microphone", systemImage: "arrow.up.right")
        }
        if app.pasteAccess {
          Label("Auto-Paste allowed", systemImage: "checkmark.circle.fill")
            .symbolRenderingMode(.multicolor).font(.callout)
        } else {
          Button {
            app.enablePasteAccess()
          } label: {
            Label("Allow Auto-Paste", systemImage: "arrow.up.right")
          }
        }
      }.buttonStyle(SilverButton())
    }.surface(12)
  }

  @ViewBuilder private var commands: some View {
    VStack(alignment: .leading, spacing: 12) {
      setting(
        "Spoken commands", "Format text as you speak or insert a saved phrase.", $app.commands)
      Divider()
      HStack(spacing: 6) {
        ForEach(["New line", "New paragraph", "Comma", "Question mark", "Full stop"], id: \.self) {
          label in
          Text(label).font(.system(size: 11, weight: .medium)).padding(.horizontal, 9).padding(
            .vertical, 6
          ).background(.primary.opacity(0.08), in: Capsule())
        }
      }.opacity(app.commands ? 1 : 0.5)
    }.surface()
    ShortcutEditor(rules: $app.rules).surface()
  }

  private var rewrite: some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 9) {
        InfoLabel(
          icon: "text.book.closed", title: "Custom Vocabulary",
          detail:
            "Works even when Rewrite is off. Help Cricket recognize unusual names and words it often mishears. Separate them with commas, like Siobhan, Acme Labs, TinyASR. These are spelling hints, not automatic replacements."
        )
        TextField("Custom Vocabulary", text: $app.vocabulary, prompt: Text("")).labelsHidden()
          .insetField()
      }.surface(12)
      setting(
        "Rewrite transcripts",
        "Sends text to your model. Audio stays on your Mac.",
        $app.rewrite
      ).surface(12)
      VStack(alignment: .leading, spacing: 7) {
        HStack {
          Label("Chat completions", systemImage: "server.rack").font(.headline)
          Spacer()
          small(app.rewrite ? "Enabled" : "Off")
        }
        TextField("Endpoint URL", text: $app.endpoint).insetField()
        HStack {
          TextField("Model ID", text: $app.model).insetField()
          SecureField("API key · this session", text: $app.token).insetField()
        }
        Divider()
        Label("Instructions", systemImage: "text.alignleft").font(.headline)
        TextEditor(text: $app.prompt).scrollContentBackground(.hidden).frame(height: 56)
          .insetField().accessibilityLabel("Instructions")
      }.surface(12)
    }.disabled(app.recording || app.busy)
  }

  private func select(_ policy: Retention) {
    guard !recents.locked, !recents.authenticating, policy != recents.policy else { return }
    if recents.entries.isEmpty
      || (recents.policy != .session
        && (policy == .forever || (policy.duration ?? 0) >= (recents.policy.duration ?? .infinity)))
    {
      recents.change(to: policy)
    } else {
      pending = policy
    }
  }

  private var history: some View {
    VStack(spacing: 12) {
      if let message = recents.issue {
        Text(message).font(.callout).foregroundStyle(.orange)
      }
      if recents.locked || recents.authenticating {
        Spacer()
        Image(systemName: "lock.fill").font(.system(size: 32, weight: .light)).foregroundStyle(
          .secondary)
        Text(recents.authenticating ? "Waiting for authentication…" : "Recents is locked").font(
          .title3.weight(.semibold))
        if !recents.authenticating {
          if recents.needsUpgrade {
            Button("Upgrade to Touch ID") { confirmUpgrade = true }.buttonStyle(SilverButton())
              .alert("Replace the previous lock?", isPresented: $confirmUpgrade) {
                Button("Upgrade") { recents.authenticate(.upgrade) }
                Button("Cancel", role: .cancel) {}
              } message: {
                Text(
                  "Your previous lock accepts a Mac password. This upgrade re-encrypts Recents. "
                    + biometricWarning)
              }
          } else {
            Button("Unlock Recents") { recents.authenticate(.unlock) }.buttonStyle(SilverButton())
          }
        }
        Spacer()
      } else {
        historyList
        Divider()
        historySettings
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
      .onAppear {
        recents.setVisible(true)
        if recents.locked && !recents.needsUpgrade { recents.authenticate(.unlock) }
      }
      .onChange(of: recents.locked) { _, locked in
        if locked { pending = nil }
      }
      .onDisappear {
        pending = nil
        recents.setVisible(false)
      }
      .task(id: copyCount) {
        if copied != nil {
          try? await Task.sleep(for: .seconds(1.5))
          if !Task.isCancelled { copied = nil }
        }
      }
  }

  @ViewBuilder private var historyList: some View {
    if recents.entries.isEmpty {
      Spacer()
      Image(systemName: "waveform").font(.system(size: 34, weight: .light)).foregroundStyle(
        .secondary)
      Text("No dictations yet").font(.title3.weight(.semibold))
      small("Your dictations will appear here.")
      Spacer()
    } else {
      ScrollView {
        LazyVStack(spacing: 9) {
          ForEach(recents.entries) { entry in
            HStack(alignment: .top, spacing: 16) {
              VStack(alignment: .leading, spacing: 5) {
                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                  .font(.caption).foregroundStyle(.secondary)
                Text(entry.text).lineSpacing(3).textSelection(.enabled)
              }.frame(maxWidth: .infinity, alignment: .leading)
              Button {
                guard app.copy(entry.text) else { return }
                copyCount += 1
                copied = entry.id
              } label: {
                CopyIndicator(copied: copied == entry.id)
              }.buttonStyle(.plain).help("Copy")
                .accessibilityLabel(copied == entry.id ? "Copied" : "Copy transcript")
            }.surface()
          }
        }
      }.id(recents.entries.first?.id)
      if recents.hasOlder || recents.hasNewer {
        HStack {
          Button("← Newer") { recents.newer() }.disabled(!recents.hasNewer)
            .opacity(recents.hasNewer ? 1 : 0.4)
          Spacer()
          Button("Older →") { recents.older() }.disabled(!recents.hasOlder)
            .opacity(recents.hasOlder ? 1 : 0.4)
        }.buttonStyle(SilverButton())
      }
    }
  }

  private var historySettings: some View {
    VStack(spacing: 12) {
      HStack(spacing: 12) {
        InfoLabel(
          icon: recents.protected ? "lock.fill" : "lock.open", title: "Lock Recents",
          detail:
            "Encrypt existing and new transcripts with a Touch ID–only key on this Mac. Recents locks when you close it or switch apps. Turn off the lock before changing enrolled fingerprints."
        )
        Spacer()
        Toggle(
          "Lock Recents",
          isOn: Binding(get: { recents.protected }, set: { _ in changeProtection = true })
        ).labelsHidden().tint(Color(nsColor: .systemGreen))
      }
      .alert(
        recents.protected ? "Turn off encryption?" : "Encrypt and lock Recents?",
        isPresented: $changeProtection
      ) {
        Button(recents.protected ? "Turn off" : "Encrypt Recents") {
          recents.authenticate(recents.protected ? .disable : .enable)
        }
        Button("Cancel", role: .cancel) {}
      } message: {
        if recents.protected {
          Text(
            "After authentication, existing and future dictations in Recents will be readable without unlocking."
          )
        } else {
          Text(biometricWarning)
        }
      }
      if let next = pending {
        VStack(alignment: .leading, spacing: 8) {
          if next == .session {
            small(
              "Delete all saved dictations now? Future dictations will stay in memory until you quit."
            )
          } else if recents.policy == .session {
            small("Clear this session’s dictations and keep future ones for the selected period?")
          } else {
            small("Permanently delete dictations older than the new limit?")
          }
          HStack {
            Text(next.label).font(.headline)
            Spacer()
            Button("Cancel") { pending = nil }
            Button("Change and delete", role: .destructive) {
              pending = nil
              recents.change(to: next)
            }
          }.buttonStyle(SilverButton())
        }.surface(12)
      } else {
        HStack(spacing: 12) {
          InfoLabel(
            icon: "clock.arrow.circlepath", title: "Keep dictations",
            detail:
              "Until I quit keeps the last 30 dictations in memory and clears them when Cricket quits. Other options save transcripts on this Mac for the time you choose."
          )
          Spacer()
          ChoiceMenu(
            title: "Keep dictations", options: Retention.allCases,
            selection: Binding(get: { recents.policy }, set: select),
            width: 176, name: { $0.label }, visibleRows: 8)
        }
      }
    }
  }
}

struct CopyIndicator: View {
  let copied: Bool
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    ZStack {
      Image(systemName: "doc.on.doc")
        .foregroundStyle(.black)
        .scaleEffect(copied ? 0.65 : 1).opacity(copied ? 0 : 1)
      Image(systemName: "checkmark")
        .foregroundStyle(Color(nsColor: .systemGreen))
        .scaleEffect(copied ? 1 : 0.65).opacity(copied ? 1 : 0)
    }
    .frame(width: 30, height: 30)
    .controlSurface()
    .animation(reduced ? nil : .snappy(duration: 0.26), value: copied)
  }
}

private struct InfoLabel: View {
  let icon: String
  let title: String
  let detail: String
  @State private var showingInfo = false

  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: icon).foregroundStyle(.secondary).frame(width: 18)
        .padding(.trailing, 5).accessibilityHidden(true)
      Text(title).font(.headline)
      Button {
        showingInfo.toggle()
      } label: {
        Image(systemName: "info.circle").foregroundStyle(.secondary)
          .frame(width: 22, height: 22).contentShape(Rectangle())
      }
      .buttonStyle(.plain).accessibilityLabel("About \(title)").help("About \(title)")
      .panelTip(isPresented: $showingInfo, width: 276, trailing: false) {
        Text(detail).font(.callout).lineSpacing(2)
          .frame(width: 248, alignment: .leading).fixedSize(horizontal: false, vertical: true)
          .padding(14)
      }
    }
  }
}

private struct ShortcutEditor: View {
  private struct Shortcut: Identifiable, Equatable {
    let id = UUID()
    var trigger = ""
    var replacement = ""
  }

  @Binding private var rules: String
  @State private var shortcuts: [Shortcut]
  @State private var raw: Bool
  @FocusState private var focused: UUID?

  init(rules: Binding<String>) {
    _rules = rules
    let lines = rules.wrappedValue.split(separator: "\n")
    let entries = lines.compactMap { line -> Shortcut? in
      let parts = line.components(separatedBy: "=>")
      guard parts.count == 2 else { return nil }
      return Shortcut(
        trigger: parts[0].trimmingCharacters(in: .whitespaces),
        replacement: parts[1].trimmingCharacters(in: .whitespaces)
          .replacingOccurrences(of: "\\n", with: "\n"))
    }
    _shortcuts = State(initialValue: entries)
    // Keep partially edited legacy rules intact.
    _raw = State(initialValue: entries.count != lines.count)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Label("Personal shortcuts", systemImage: "text.insert").font(.headline)
        Spacer()
        if !raw {
          Button {
            let entry = Shortcut()
            shortcuts.append(entry)
            focused = entry.id
          } label: {
            Label("Add", systemImage: "plus")
          }.buttonStyle(SilverButton())
        }
      }
      if raw {
        Text("Enter one trigger => replacement per line. Use \\n for a line break.")
          .font(.callout).foregroundStyle(.secondary)
        TextEditor(text: $rules).scrollContentBackground(.hidden)
          .frame(height: 120).insetField().accessibilityLabel("Personal shortcuts")
      } else {
        Text("Say the phrase on its own to insert the text on the right.")
          .font(.callout).foregroundStyle(.secondary)
        ForEach($shortcuts) { $entry in
          HStack(spacing: 10) {
            TextField("Spoken phrase", text: $entry.trigger)
              .focused($focused, equals: entry.id).insetField().frame(width: 148)
            Image(systemName: "arrow.right").foregroundStyle(.secondary)
            TextField("Text to insert", text: $entry.replacement, axis: .vertical)
              .lineLimit(1...4).insetField()
            Button {
              let id = entry.id
              shortcuts.removeAll { $0.id == id }
            } label: {
              Image(systemName: "minus").frame(width: 26, height: 26).controlSurface()
            }.buttonStyle(.plain).help("Remove shortcut").accessibilityLabel("Remove shortcut")
          }
        }
        if shortcuts.contains(where: { $0.trigger.contains("=>") || $0.replacement.contains("=>") })
        {
          Text("Remove => from the phrase or replacement to enable that shortcut.")
            .font(.callout).foregroundStyle(.secondary)
        }
      }
    }.onChange(of: shortcuts) {
      rules = shortcuts.map {
        $0.trigger.replacingOccurrences(of: "\n", with: " ") + " => "
          + $0.replacement.replacingOccurrences(of: "\n", with: "\\n")
      }.joined(separator: "\n")
    }
  }
}

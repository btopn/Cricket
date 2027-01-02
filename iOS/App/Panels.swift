import SwiftUI

enum Panel: String, CaseIterable, Identifiable {
  case general = "General"
  case models = "Models"
  case commands = "Commands"
  case rewrite = "Rewrite"
  case recents = "Recents"
  case setup = "Keyboard"
  static let tabs: [Panel] = [.general, .models, .commands, .rewrite]
  var id: Self { self }
  var icon: String {
    switch self {
    case .general: "slider.horizontal.3"
    case .models: "square.stack.3d.up"
    case .commands: "command"
    case .rewrite: "wand.and.stars"
    case .recents: "clock.arrow.circlepath"
    case .setup: "keyboard"
    }
  }
  var title: String { Self.tabs.contains(self) ? "Settings" : rawValue }
}

// A silver menu that matches the Mac's, backed by the system picker.
struct ChoiceMenu<Option: Hashable>: View {
  let title: String
  let options: [Option]
  @Binding var selection: Option
  let name: (Option) -> String
  var icon: ((Option) -> String)? = nil

  var body: some View {
    Menu {
      Picker(title, selection: $selection) {
        ForEach(options, id: \.self) { option in
          if let icon {
            Label(name(option), systemImage: icon(option)).tag(option)
          } else {
            Text(name(option)).tag(option)
          }
        }
      }
    } label: {
      HStack(spacing: 7) {
        Text(name(selection)).lineLimit(1).truncationMode(.middle)
        Image(systemName: "chevron.down").font(.caption2)
      }.font(.system(size: 14, weight: .medium))
        .padding(.horizontal, 14).frame(height: SilverButton.height)
        .controlSurface().contentShape(Capsule())
    }.accessibilityLabel(title).accessibilityValue(name(selection))
  }
}

struct Explanation: View {
  let text: LocalizedStringKey
  init(_ text: LocalizedStringKey) { self.text = text }
  var body: some View {
    Text(text).font(.system(size: 14)).lineSpacing(2)
      .foregroundStyle(Color(uiColor: .neutral(dark: 0.67, light: 0.36)))
      .fixedSize(horizontal: false, vertical: true)
  }
}

struct InfoLabel: View {
  let icon: String
  let title: String
  let detail: String
  @State private var showing = false

  var body: some View {
    HStack(spacing: 2) {
      Label(title, systemImage: icon).font(.system(size: 16, weight: .semibold)).lineLimit(1)
      Button {
        showing.toggle()
      } label: {
        Image(systemName: "info.circle").font(.system(size: 14)).foregroundStyle(.secondary)
          .frame(width: 32, height: 32).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityLabel("About \(title)")
        .popover(isPresented: $showing) {
          Text(detail).font(.system(size: 15)).lineSpacing(3)
            .frame(width: 270, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            .padding(18).presentationCompactAdaptation(.popover)
        }
    }
  }
}

// A name on the left, a control on the right.
struct Row<Control: View>: View {
  let icon: String
  let title: String
  var detail: String? = nil
  @ViewBuilder let control: Control

  var body: some View {
    HStack(spacing: 10) {
      if let detail {
        InfoLabel(icon: icon, title: title, detail: detail)
      } else {
        Label(title, systemImage: icon).font(.system(size: 16, weight: .semibold)).lineLimit(1)
      }
      Spacer(minLength: 6)
      control
    }.labelStyle(AlignedLabel()).frame(minHeight: 36)
  }
}

private struct AlignedLabel: LabelStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 10) {
      configuration.icon.font(.system(size: 15, weight: .regular)).frame(width: 22)
      configuration.title
    }
  }
}

private struct Allowed: LabelStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 6) {
      configuration.icon.foregroundStyle(.white, Color(uiColor: .systemGreen))
      configuration.title.foregroundStyle(.secondary)
    }
  }
}

struct SwitchRow: View {
  let icon: String
  let title: String
  var detail: String? = nil
  @Binding var value: Bool
  var body: some View {
    Row(icon: icon, title: title, detail: detail) {
      Toggle(title, isOn: $value).labelsHidden().tint(Color(uiColor: .systemGreen))
    }
  }
}

// Gives every tab the same space around its words, whatever their length.
private struct EvenTabs: Layout {
  private func widths(_ tabs: Subviews, in total: CGFloat) -> [CGFloat] {
    let ideal = tabs.map { $0.sizeThatFits(.unspecified).width }
    let spare = (total - ideal.reduce(0, +)) / CGFloat(max(tabs.count, 1))
    return ideal.map { max(0, $0 + spare) }
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    return CGSize(
      width: proposal.width ?? sizes.map(\.width).reduce(0, +),
      height: sizes.map(\.height).max() ?? 0)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var x = bounds.minX
    for (tab, width) in zip(subviews, widths(subviews, in: bounds.width)) {
      tab.place(
        at: CGPoint(x: x, y: bounds.minY),
        proposal: ProposedViewSize(width: width, height: bounds.height))
      x += width
    }
  }
}

struct PanelView: View {
  @Namespace private var tabs
  @ObservedObject var app: DictationSession
  @State private var page: Panel
  @State private var clear = false
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduced

  init(app: DictationSession, initial: Panel) {
    self.app = app
    _page = State(initialValue: initial)
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      if Panel.tabs.contains(page) { tabStrip.padding(.horizontal, 16).padding(.bottom, 12) }
      switch page {
      case .models: ModelLibrary(app: app)
      case .recents: RecentsView(app: app, recents: app.recents)
      case .setup: scroll { Setup(app: app) }
      case .general: scroll { General(app: app) { page = .setup } }
      case .commands: scroll { commands }
      case .rewrite: scroll { rewrite }
      }
    }
    .background(Color(uiColor: .cricketBackground).ignoresSafeArea())
    .foregroundStyle(.primary).tint(Color(white: 0.55))
    .presentationDragIndicator(.visible)
  }

  private func scroll<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) { content() }
        .padding(.horizontal, 16).padding(.bottom, 24)
    }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
  }

  private var header: some View {
    HStack(spacing: 10) {
      Mark(width: 32)
      Text(page.title).font(.system(size: 25, weight: .semibold)).tracking(-0.7)
        .accessibilityAddTraits(.isHeader)
      Spacer()
      if page == .recents { RecentsActions(recents: app.recents, clear: $clear) }
      Button("Done") { dismiss() }.buttonStyle(SilverButton())
    }.padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 16)
  }

  private var tabStrip: some View {
    EvenTabs {
      ForEach(Panel.tabs) { tab in
        Button {
          withAnimation(reduced ? nil : .spring(duration: 0.32, bounce: 0.16)) { page = tab }
        } label: {
          HStack(spacing: 5) {
            Image(systemName: tab.icon).font(.system(size: 11, weight: .medium))
            Text(tab.rawValue).lineLimit(1).minimumScaleFactor(0.8)
          }.font(.system(size: 13, weight: .medium))
            .foregroundStyle(page == tab ? Color.black : Color.primary.opacity(0.78))
            .frame(maxWidth: .infinity).frame(height: 38).contentShape(Capsule())
            .background {
              if page == tab {
                Color.clear.controlSurface().matchedGeometryEffect(id: "selection", in: tabs)
              }
            }
        }.buttonStyle(.plain).accessibilityAddTraits(page == tab ? .isSelected : [])
      }
    }.padding(4).background(Color.primary.opacity(0.08), in: Capsule())
  }

  // MARK: Commands

  @ViewBuilder private var commands: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Spoken commands").font(.system(size: 16, weight: .semibold))
          Explanation("Format text as you speak or insert a saved phrase.")
        }
        Spacer(minLength: 0)
        Toggle("Spoken commands", isOn: $app.commands).labelsHidden()
          .tint(Color(uiColor: .systemGreen))
      }
      Divider()
      Flow(spacing: 8) {
        ForEach(["New line", "New paragraph", "Comma", "Question mark", "Full stop"], id: \.self) {
          Text($0).font(.system(size: 13, weight: .medium)).padding(.horizontal, 12)
            .padding(.vertical, 7).background(.primary.opacity(0.08), in: Capsule())
        }
      }.opacity(app.commands ? 1 : 0.5)
    }.surface()
    ShortcutEditor(rules: $app.rules).surface()
  }

  // MARK: Rewrite

  private var rewrite: some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 10) {
        InfoLabel(
          icon: "text.book.closed", title: "Custom Vocabulary",
          detail:
            "Works even when Rewrite is off. Help Cricket recognize unusual names and words it often mishears. Separate them with commas, like Siobhan, Acme Labs, TinyASR. These are spelling hints, not automatic replacements."
        ).labelStyle(AlignedLabel())
        TextField("Names and terms, separated by commas", text: $app.vocabulary, axis: .vertical)
          .lineLimit(1...4).insetField().accessibilityLabel("Custom Vocabulary")
      }.surface()
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Rewrite transcripts").font(.system(size: 16, weight: .semibold))
          Explanation("Sends text to your model. Audio stays on your iPhone.")
        }
        Spacer(minLength: 0)
        Toggle("Rewrite transcripts", isOn: $app.rewrite).labelsHidden()
          .tint(Color(uiColor: .systemGreen))
      }.surface()
      VStack(alignment: .leading, spacing: 10) {
        InfoLabel(
          icon: "server.rack", title: "Chat completions",
          detail:
            "Use any service that speaks the OpenAI chat completions format over HTTPS. To keep text at home, run Ollama on your Mac and enter its address on your network, like http://your-mac.local:11434/v1/chat/completions."
        ).labelStyle(AlignedLabel())
        Group {
          TextField("Endpoint URL", text: $app.endpoint).keyboardType(.URL)
          TextField("Model ID", text: $app.model)
          SecureField("API key · this session", text: $app.token)
        }.textInputAutocapitalization(.never).autocorrectionDisabled().insetField()
        Divider().padding(.vertical, 4)
        Label("Instructions", systemImage: "text.alignleft").labelStyle(AlignedLabel())
          .font(.system(size: 16, weight: .semibold))
        TextField("Instructions", text: $app.prompt, axis: .vertical).lineLimit(3...8)
          .insetField()
      }.surface()
    }.disabled(app.recording || app.busy)
  }
}

private struct General: View {
  @ObservedObject var app: DictationSession
  let openSetup: () -> Void
  @State private var choosingMode = false

  var body: some View {
    VStack(spacing: 8) {
      Row(icon: "keyboard", title: "Cricket Keyboard") {
        Button(Setup.keyboardAdded ? "Added" : "Set up", action: openSetup)
          .buttonStyle(SilverButton())
      }
      Divider()
      Row(icon: "capsule", title: "Voice Control") {
        Button {
          choosingMode = true
        } label: {
          HStack(spacing: 7) {
            Text(app.mode.rawValue)
            Image(systemName: "chevron.down").font(.caption2)
          }.font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 14).frame(height: SilverButton.height).controlSurface()
        }.buttonStyle(.plain).accessibilityLabel("Voice Control")
          .accessibilityValue(app.mode.rawValue)
          .popover(isPresented: $choosingMode, arrowEdge: .top) {
            ModeChooser(selection: $app.mode) { choosingMode = false }
              .presentationCompactAdaptation(.popover)
          }
      }
      Divider()
      Row(icon: "circle.lefthalf.filled", title: "Appearance") {
        ChoiceMenu(
          title: "Appearance", options: Theme.allCases, selection: $app.theme,
          name: { $0.rawValue }, icon: { $0.icon })
      }
      Divider()
      SwitchRow(
        icon: app.recordingSounds && app.cueVolume > 0 ? "speaker.wave.2" : "speaker.slash",
        title: "Recording Sounds", value: $app.recordingSounds)
      if app.recordingSounds {
        HStack(spacing: 12) {
          Slider(value: $app.cueVolume, in: 0...1) {
            Text("Recording sound volume")
          } onEditingChanged: { editing in
            if !editing { app.previewCue() }
          }.tint(Color(uiColor: .neutral(dark: 0.85, light: 0.25)))
          Text(app.cueVolume, format: .percent.precision(.fractionLength(0)))
            .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            .frame(width: 44, alignment: .trailing)
        }.padding(.leading, 32)
      }
      Divider()
      SwitchRow(icon: "iphone.radiowaves.left.and.right", title: "Haptics", value: $app.haptics)
    }.surface(14)

    VStack(spacing: 8) {
      SwitchRow(
        icon: "text.bubble", title: "Live Preview",
        detail: "See a draft above the keyboard as you speak. Words and punctuation can change.",
        value: $app.livePreview)
      Divider()
      SwitchRow(
        icon: "text.insert", title: "Auto-Insert",
        detail:
          "Finish on the Cricket keyboard and your dictation goes straight into the text field. Your clipboard is left alone. When this is off, tap Insert above the keyboard.",
        value: $app.autoInsert)
      if app.autoInsert {
        Divider()
        SwitchRow(
          icon: "character.cursor.ibeam", title: "Type as You Speak",
          detail:
            "Stream the draft into the text field and revise it as you talk. Moving the cursor or editing the draft stops live updates. The app you’re typing in can save or send the draft before you finish.",
          value: $app.liveTyping)
      }
      Divider()
      SwitchRow(
        icon: "doc.on.clipboard", title: "Copy When Finished",
        detail:
          "Copies dictations you make in the Cricket app or from the Action button. Keyboard dictations never touch the clipboard.",
        value: $app.copies)
    }.surface(14).disabled(app.recording || app.busy)

    VStack(spacing: 8) {
      Row(
        icon: "mic", title: "Keep Mic Ready",
        detail:
          "iOS doesn’t let keyboards use the microphone, so the Cricket app listens for them. Keeping it ready after a dictation means the next one starts without leaving your app. iOS shows an orange dot during that time. Cricket throws the sound away unless you’re dictating."
      ) {
        ChoiceMenu(
          title: "Keep microphone ready", options: Warmth.allCases, selection: $app.warmth,
          name: { $0.label })
      }
      Divider()
      SwitchRow(
        icon: "platter.filled.top.iphone", title: "Dynamic Island",
        detail:
          "Shows when Cricket is listening, with Finish and Discard buttons, in the Dynamic Island and on the Lock Screen. It never shows your words.",
        value: $app.liveActivity)
      Divider()
      Row(icon: "hand.raised", title: "Microphone") {
        if app.microphoneAllowed {
          Label("Allowed", systemImage: "checkmark.circle.fill").labelStyle(Allowed())
            .font(.system(size: 15))
        } else {
          Button("Allow") { app.requestMicrophone() }.buttonStyle(SilverButton())
        }
      }
    }.surface(14)

    VStack(spacing: 14) {
      Link(destination: URL(string: "https://buymeacoffee.com/btopn")!) {
        HStack(spacing: 8) {
          Image(systemName: "cup.and.saucer.fill")
          Text("Buy Me a Coffee")
        }
        .font(.system(size: 15, weight: .semibold)).foregroundStyle(.black)
        .padding(.horizontal, 20).frame(height: 44)
        .background(Color(red: 1, green: 221.0 / 255, blue: 0), in: Capsule())
        .overlay(Capsule().strokeBorder(.black.opacity(0.12)))
      }.buttonStyle(.plain)
      Text(
        "Cricket \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · Speech stays on your iPhone"
      )
      .font(.footnote).foregroundStyle(.secondary)
    }.frame(maxWidth: .infinity).padding(.top, 12)
  }
}

private struct ModeChooser: View {
  @Binding var selection: FloatMode
  let close: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    VStack(spacing: 3) {
      HStack(spacing: 10) {
        Spacer()
        Text("Idle").frame(width: 80)
        Text("Recording").frame(width: 80)
      }.font(.footnote.weight(.medium)).foregroundStyle(.secondary)
        .padding(.horizontal, 10).padding(.vertical, 5)
      ForEach(FloatMode.allCases, id: \.self) { mode in
        Button {
          selection = mode
          close()
        } label: {
          HStack(spacing: 10) {
            HStack(spacing: 6) {
              Image(systemName: "checkmark").font(.caption.bold())
                .opacity(selection == mode ? 1 : 0)
              Text(mode.rawValue).font(.system(size: 15, weight: .medium)).lineLimit(1)
                .fixedSize()
            }
            Spacer(minLength: 0)
            ModeSample(mode: mode, active: false, phase: 0)
            TimelineView(.animation(paused: reduced)) { context in
              let time = context.date.timeIntervalSinceReferenceDate
              ModeSample(mode: mode, active: true, phase: reduced ? 0 : time * 4)
            }
          }.padding(.horizontal, 10).frame(height: 48)
            .background(
              .primary.opacity(selection == mode ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 12)
            )
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(mode.rawValue)
          .accessibilityHint(mode.description)
          .accessibilityAddTraits(selection == mode ? .isSelected : [])
      }
    }.frame(width: 314).padding(10)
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
  @FocusState private var focused: UUID?

  init(rules: Binding<String>) {
    _rules = rules
    _shortcuts = State(
      initialValue: rules.wrappedValue.split(separator: "\n").compactMap { line in
        let parts = line.components(separatedBy: "=>")
        guard parts.count == 2 else { return nil }
        return Shortcut(
          trigger: parts[0].trimmingCharacters(in: .whitespaces),
          replacement: parts[1].trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "\\n", with: "\n"))
      })
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Label("Personal shortcuts", systemImage: "text.insert").labelStyle(AlignedLabel())
          .font(.system(size: 16, weight: .semibold))
        Spacer()
        Button {
          let entry = Shortcut()
          withAnimation(.snappy) { shortcuts.append(entry) }
          focused = entry.id
        } label: {
          Label("Add", systemImage: "plus")
        }.buttonStyle(SilverButton())
      }
      Explanation("Say the phrase on its own to insert the text below it.")
      ForEach($shortcuts) { $entry in
        HStack(alignment: .top, spacing: 10) {
          VStack(spacing: 0) {
            TextField("Spoken phrase", text: $entry.trigger)
              .focused($focused, equals: entry.id).textInputAutocapitalization(.never)
              .font(.system(size: 16, weight: .medium))
              .padding(.horizontal, 13).padding(.vertical, 11)
            Divider().padding(.leading, 13)
            TextField("Text to insert", text: $entry.replacement, axis: .vertical)
              .lineLimit(1...6).padding(.horizontal, 13).padding(.vertical, 11)
          }
          .background(
            Color(uiColor: .neutral(dark: 0.065, light: 0.965)),
            in: RoundedRectangle(cornerRadius: 12)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.11))
              .allowsHitTesting(false))
          Button {
            let id = entry.id
            withAnimation(.snappy) { shortcuts.removeAll { $0.id == id } }
          } label: {
            Image(systemName: "minus").font(.system(size: 13, weight: .semibold))
              .frame(width: 30, height: 30).controlSurface()
              .padding(.vertical, 7).contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityLabel("Remove shortcut")
        }
      }
      if shortcuts.contains(where: { $0.trigger.contains("=>") || $0.replacement.contains("=>") }) {
        Explanation("Remove => from the phrase or replacement to enable that shortcut.")
      }
    }.onChange(of: shortcuts) {
      rules = shortcuts.map {
        $0.trigger.replacingOccurrences(of: "\n", with: " ") + " => "
          + $0.replacement.replacingOccurrences(of: "\n", with: "\\n")
      }.joined(separator: "\n")
    }
  }
}

// Wrap chips onto as many lines as they need.
struct Flow: Layout {
  var spacing: CGFloat = 8

  private func arrange(_ subviews: Subviews, in width: CGFloat) -> (CGSize, [CGPoint]) {
    var points: [CGPoint] = []
    var x: CGFloat = 0
    var y: CGFloat = 0
    var row: CGFloat = 0
    var widest: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x > 0 && x + size.width > width {
        x = 0
        y += row + spacing
        row = 0
      }
      points.append(CGPoint(x: x, y: y))
      x += size.width + spacing
      widest = max(widest, x - spacing)
      row = max(row, size.height)
    }
    return (CGSize(width: widest, height: y + row), points)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    arrange(subviews, in: proposal.width ?? .infinity).0
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let (_, points) = arrange(subviews, in: bounds.width)
    for (view, point) in zip(subviews, points) {
      view.place(
        at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
    }
  }
}

import SwiftUI

private struct DictationButton: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .controlSurface().opacity(configuration.isPressed ? 0.85 : 1)
      .contentShape(Capsule())
      .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
  }
}

struct Home: View {
  @ObservedObject var app: DictationSession
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var waitingForMic = false
  @State private var copies = 0
  @State private var copied = false

  private var starting: Bool { app.busy && app.processingSince == nil && !app.recording }
  private var showingDraft: Bool { app.recording && app.livePreview }
  private var showingResult: Bool { app.latest != nil && !app.recording && !app.busy }
  private var raised: Bool { showingDraft || showingResult }
  private var buttonLabel: String {
    if app.recording { return "Finish" }
    if app.busy && app.processingSince != nil {
      return app.rewriting ? "Rewriting…" : "Transcribing on iPhone…"
    }
    return starting && waitingForMic ? "Starting microphone…" : "Start dictation"
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      stage
      controls
      Divider()
      footer
    }
    .background(Color(uiColor: .cricketBackground).ignoresSafeArea())
    .tint(.gray)
    .sheet(item: $app.panel) { page in
      PanelView(app: app, initial: page).preferredColorScheme(app.theme.scheme)
    }
    .onAppear {
      guard !app.welcomed else { return }
      app.welcomed = true
      app.panel = .setup
    }
    .sensoryFeedback(.impact(weight: .medium), trigger: app.recording) { _, _ in app.haptics }
  }

  private var header: some View {
    HStack(spacing: 2) {
      icon("clock.arrow.circlepath", "Recents", .recents)
      icon("slider.horizontal.3", "Settings", .general)
      Spacer()
      Mark(width: 30).padding(.trailing, 6)
      Text("Cricket").font(.system(size: 21, weight: .semibold)).tracking(-0.6)
    }.padding(.leading, 10).padding(.trailing, 20).frame(height: 52)
  }

  private func icon(_ symbol: String, _ name: String, _ panel: Panel) -> some View {
    Button {
      app.panel = panel
    } label: {
      Image(systemName: symbol).font(.system(size: 19)).frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(name)
  }

  private var stage: some View {
    GeometryReader { proxy in
      let width = min(proxy.size.width - 40, 460)
      VStack(spacing: raised ? 26 : 0) {
        Signal(
          samples: app.samples, recording: app.recording, processing: app.processingSince,
          span: width - 4
        )
        .frame(width: width, height: 96).id(width)
        .scaleEffect(x: 1, y: raised ? 0.6 : 1)
        .accessibilityHidden(true)
        if showingDraft {
          LiveCaption(draft: app.draft, size: 23, lines: 5)
            .frame(width: width, height: 152).transition(.opacity)
        } else if showingResult, let text = app.latest {
          result(text).frame(width: width).padding(.bottom, 14).transition(
            reduced ? .opacity : .opacity.combined(with: .offset(y: 10)))
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .animation(reduced ? nil : .smooth(duration: 0.3), value: raised)
      .animation(reduced ? nil : .smooth(duration: 0.3), value: showingDraft)
    }
  }

  private func result(_ text: String) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      ViewThatFits(in: .vertical) {
        resultText(text)
        ScrollView { resultText(text) }.scrollBounceBehavior(.basedOnSize)
      }.frame(maxHeight: 210)
      HStack(spacing: 10) {
        ShareLink(item: text) {
          Label("Share", systemImage: "square.and.arrow.up")
        }.buttonStyle(SilverButton())
        Spacer()
        Button {
          app.copy(text)
          copied = true
          copies += 1
        } label: {
          CopyIndicator(copied: copied)
        }.buttonStyle(.plain).accessibilityLabel(copied ? "Copied" : "Copy transcript")
      }
    }
    .surface()
    .task(id: copies) {
      guard copied else { return }
      try? await Task.sleep(for: .seconds(1.5))
      if !Task.isCancelled { copied = false }
    }
  }

  private func resultText(_ text: String) -> some View {
    Text(text).font(.system(size: 18)).lineSpacing(4).textSelection(.enabled)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityIdentifier("result")
  }

  private var controls: some View {
    VStack(spacing: 4) {
      Button {
        app.toggle()
      } label: {
        HStack(spacing: 11) {
          if app.recording { RoundedRectangle(cornerRadius: 2.5).frame(width: 12, height: 12) }
          Text(buttonLabel).font(.system(size: 17, weight: .semibold))
          if app.recording {
            Text(clock(app.elapsed)).font(.system(size: 17, weight: .medium)).monospacedDigit()
          }
        }.id(buttonLabel).transition(.opacity)
          .frame(width: 262, height: 56).foregroundStyle(.black)
          .animation(reduced ? nil : .easeInOut(duration: 0.16), value: buttonLabel)
      }.buttonStyle(DictationButton()).disabled(app.busy)
        .task(id: starting) {
          waitingForMic = false
          guard starting else { return }
          try? await Task.sleep(for: .milliseconds(180))
          if !Task.isCancelled { waitingForMic = true }
        }
      underline
        .font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        .frame(height: 66).padding(.horizontal, 24)
        .animation(reduced ? nil : .easeInOut(duration: 0.18), value: app.recording)
        .animation(reduced ? nil : .easeInOut(duration: 0.18), value: app.notice)
    }
  }

  @ViewBuilder private var underline: some View {
    if app.recording {
      if app.handoff {
        WayBack()
      } else {
        Button("Discard") { app.finish(cancel: true) }.buttonStyle(.plain)
          .padding(.vertical, 12).padding(.horizontal, 24).contentShape(Rectangle())
      }
    } else if app.notice {
      Text(app.status).lineLimit(3)
    } else if let file = app.installing {
      Text("Downloading " + file + "…")
    } else if app.warmUntil != nil && !app.busy {
      Button {
        app.release()
      } label: {
        HStack(spacing: 7) {
          Circle().fill(.orange).frame(width: 6, height: 6)
          Text("Microphone ready for the keyboard")
          Text("Turn off").foregroundStyle(.primary)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
    } else if app.rewrite && !app.busy {
      Text("Rewrite enabled")
    } else {
      Color.clear
    }
  }

  private var footer: some View {
    HStack(spacing: 12) {
      Button {
        app.panel = .models
      } label: {
        HStack(spacing: 7) {
          Image(systemName: "square.stack.3d.up")
          Text(
            app.pack.isEmpty
              ? "TinyASR" : URL(fileURLWithPath: app.pack).deletingPathExtension().lastPathComponent
          ).lineLimit(1)
          Image(systemName: "chevron.up").font(.caption2)
        }.frame(height: 48).contentShape(Rectangle())
      }.accessibilityLabel("Choose speech model")
      Spacer(minLength: 0)
      Button {
        app.panel = .setup
      } label: {
        HStack(spacing: 7) {
          Image(systemName: "keyboard")
          Text("Keyboard")
          Image(systemName: "chevron.up").font(.caption2)
        }.frame(height: 48).contentShape(Rectangle())
      }.accessibilityLabel("Keyboard setup")
    }.buttonStyle(.plain).font(.system(size: 15)).padding(.horizontal, 20)
  }
}

// iOS has no way for an app to send you back to the one you came from.
private struct WayBack: View {
  @Environment(\.accessibilityReduceMotion) private var reduced

  // iPhones with a Home button have no bottom edge to swipe.
  private var swipes: Bool {
    UIApplication.shared.connectedScenes.contains {
      (($0 as? UIWindowScene)?.windows.first?.safeAreaInsets.bottom ?? 0) > 0
    }
  }

  var body: some View {
    VStack(spacing: 8) {
      Text(
        swipes
          ? "Swipe right along the bottom edge to go back.\nCricket keeps listening."
          : "Tap the app name in the top left corner to go back.\nCricket keeps listening."
      ).foregroundStyle(.primary)
      if swipes {
        PhaseAnimator([0.0, 1.0]) { phase in
          ZStack(alignment: .leading) {
            Capsule().fill(.primary.opacity(0.14)).frame(width: 92, height: 4)
            Capsule().fill(.primary.opacity(0.8)).frame(width: 30, height: 4)
              .offset(x: reduced ? 62 : phase * 62)
          }
        } animation: { phase in
          phase == 1 ? .easeInOut(duration: 1.0) : .easeIn(duration: 0.35).delay(0.5)
        }.accessibilityHidden(true)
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
        .foregroundStyle(Color(uiColor: .systemGreen))
        .scaleEffect(copied ? 1 : 0.65).opacity(copied ? 1 : 0)
    }
    .font(.system(size: 14, weight: .medium))
    .frame(width: SilverButton.height, height: SilverButton.height)
    .controlSurface()
    .animation(reduced ? nil : .snappy(duration: 0.26), value: copied)
  }
}

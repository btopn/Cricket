import SwiftUI

struct Setup: View {
  @ObservedObject var app: DictationSession
  @Environment(\.scenePhase) private var phase
  @State private var added = Self.keyboardAdded
  @State private var connected = Relay.keyboardHasChecked
  @State private var sample = ""
  @FocusState private var trying: Bool

  static var keyboardAdded: Bool {
    let id = (Bundle.main.bundleIdentifier ?? "") + ".keyboard"
    let enabled = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String] ?? []
    return enabled.contains { $0.hasPrefix(id) }
  }

  var body: some View {
    Explanation(
      "Dictate in any app. Cricket’s keyboard shows your words as you speak, and your voice never leaves this iPhone."
    ).padding(.horizontal, 4).padding(.bottom, 4)
    step(1, "Allow the microphone", done: app.microphoneAllowed) {
      if !app.microphoneAllowed {
        Button("Allow Microphone") { app.requestMicrophone() }.buttonStyle(SilverButton())
      }
    }
    step(2, "Add the keyboard", done: added && connected) {
      Explanation(
        "In Settings, tap **Keyboards**. Turn on **Cricket**, then **Allow Full Access**. If you land on the main Settings page, look for Cricket under **Apps** first."
      )
      Explanation(
        "iOS warns that a keyboard with Full Access can send what you type. Cricket’s keyboard has no network code and never saves your typing. It needs Full Access only to reach the Cricket app, which does the listening."
      )
      Button {
        openSystemSettings()
      } label: {
        Label("Open Settings", systemImage: "arrow.up.right")
      }.buttonStyle(SilverButton())
      if added && !connected {
        Explanation("Cricket is added. Its first visit below confirms Full Access.")
      }
    }
    step(3, "Try it", done: !sample.isEmpty) {
      Explanation("Tap below, hold the globe key and pick Cricket. Then tap the black button.")
      TextField("Your words land here", text: $sample, axis: .vertical).lineLimit(2...6)
        .focused($trying).insetField().accessibilityIdentifier("try")
    }
    VStack(alignment: .leading, spacing: 10) {
      Label("Start from anywhere", systemImage: "button.horizontal.top.press")
        .font(.system(size: 16, weight: .semibold))
      Explanation(
        "Add Start Dictation to the Action button, Control Center, the Lock Screen or Back Tap. It opens Cricket already listening."
      )
    }.surface()
      .onChange(of: phase) { refresh() }
      .task {
        while !Task.isCancelled {
          refresh()
          try? await Task.sleep(for: .seconds(1))
        }
      }
  }

  private func refresh() {
    let now = Self.keyboardAdded
    if now != added { added = now }
    let seen = Relay.keyboardHasChecked
    if seen != connected { connected = seen }
  }

  private func step<Content: View>(
    _ number: Int, _ title: String, done: Bool, @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        ZStack {
          if done {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 25))
              .foregroundStyle(.white, Color(uiColor: .systemGreen))
          } else {
            Circle().fill(.primary.opacity(0.1))
            Text("\(number)").font(.system(size: 14, weight: .semibold))
          }
        }.frame(width: 27, height: 27)
        Text(title).font(.system(size: 17, weight: .semibold))
      }.accessibilityElement(children: .combine).accessibilityValue(done ? "Done" : "")
      content()
    }.surface().animation(.smooth(duration: 0.25), value: done)
  }
}

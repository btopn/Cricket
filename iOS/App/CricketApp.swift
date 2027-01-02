import AppIntents
import SwiftUI

@main struct CricketApp: App {
  @StateObject private var dictation = DictationSession.shared
  @Environment(\.scenePhase) private var phase

  var body: some Scene {
    WindowGroup {
      Home(app: dictation)
        .preferredColorScheme(dictation.theme.scheme)
        .onOpenURL { dictation.open($0) }
        .onChange(of: phase, initial: true) { _, next in dictation.sceneChanged(next) }
    }
  }
}

// Siri, Spotlight, Back Tap and the Action button stand in for the Mac's
// global keyboard shortcut.
struct CricketShortcuts: AppShortcutsProvider {
  static let shortcutTileColor = ShortcutTileColor.grayBlue
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: StartDictation(),
      phrases: ["Start dictation in \(.applicationName)", "Dictate with \(.applicationName)"],
      shortTitle: "Start Dictation", systemImageName: "waveform")
    AppShortcut(
      intent: FinishDictation(), phrases: ["Finish dictation in \(.applicationName)"],
      shortTitle: "Finish Dictation", systemImageName: "stop.fill")
  }
}

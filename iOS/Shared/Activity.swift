import ActivityKit
import AppIntents
import Foundation

// Cricket's floating control on the Mac becomes the Dynamic Island and a Lock
// Screen card. They show the state of a dictation and never its words.
struct DictationAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    enum Phase: String, Codable { case ready, recording, processing }
    var phase = Phase.ready
    var started = Date()
    var until = Date()
    var samples: [Double] = []
  }
}

// Buttons outside the app run inside its process. The app installs the handler.
@MainActor enum Remote {
  static var handle: ((Command.Action) -> Void)?
}

struct StartDictation: AppIntent {
  static let title: LocalizedStringResource = "Start Dictation"
  static let description = IntentDescription("Opens Cricket and starts listening.")
  // iOS only lets an app turn on the microphone from the foreground.
  static let openAppWhenRun = true
  @MainActor func perform() async throws -> some IntentResult {
    Remote.handle?(.start)
    return .result()
  }
}

struct FinishDictation: LiveActivityIntent {
  static let title: LocalizedStringResource = "Finish Dictation"
  static let description = IntentDescription("Stops listening and transcribes your dictation.")
  @MainActor func perform() async throws -> some IntentResult {
    Remote.handle?(.finish)
    return .result()
  }
}

struct DiscardDictation: LiveActivityIntent {
  static let title: LocalizedStringResource = "Discard Dictation"
  static let description = IntentDescription("Stops listening and deletes the recording.")
  @MainActor func perform() async throws -> some IntentResult {
    Remote.handle?(.discard)
    return .result()
  }
}

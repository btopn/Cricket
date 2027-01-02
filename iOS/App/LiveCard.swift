import ActivityKit
import Foundation

// One Live Activity for as long as the microphone is available to Cricket.
@MainActor final class LiveCard {
  private var activity: Activity<DictationAttributes>?
  private var shown: DictationAttributes.ContentState?

  // Cards outlive a process that iOS ended. Clear them on the next launch.
  static func sweep() {
    Task {
      for activity in Activity<DictationAttributes>.activities {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
    }
  }

  func show(_ state: DictationAttributes.ContentState) {
    guard state != shown else { return }
    let content = ActivityContent(state: state, staleDate: .now + 3600)
    if let activity {
      shown = state
      Task { await activity.update(content) }
    } else if ActivityAuthorizationInfo().areActivitiesEnabled {
      // iOS only accepts new cards while Cricket is on screen.
      activity = try? Activity.request(attributes: DictationAttributes(), content: content)
      if activity != nil { shown = state }
    }
  }

  func end() {
    guard let activity else { return }
    self.activity = nil
    shown = nil
    Task { await activity.end(nil, dismissalPolicy: .immediate) }
  }
}

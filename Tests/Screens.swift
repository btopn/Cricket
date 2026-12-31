import SwiftUI

extension Stress {
  @MainActor static func exerciseScreens(_ app: App) async throws {
    for panel in Panel.allCases {
      app.panel = panel
      try await Task.sleep(for: .milliseconds(500))
      guard let sheet = NSApp.windows.first(where: { $0.title == "Cricket" })?.attachedSheet else {
        throw Failure("No sheet for " + panel.rawValue)
      }
      precondition(sheet.isVisible)
      measure(panel.rawValue)
      app.panel = nil
      try await Task.sleep(for: .milliseconds(460))
    }
  }
}

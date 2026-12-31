import SwiftUI

@main struct Preview {
  @MainActor static func main() throws {
    _ = NSApplication.shared
    let app = App()
    app.shortcutReady = true
    @MainActor func render(_ name: String, _ content: AnyView, _ size: NSSize) throws {
      let view = NSHostingView(rootView: content)
      view.frame = NSRect(origin: .zero, size: size)
      let window = NSWindow(
        contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
      window.appearance = NSAppearance(named: .darkAqua)
      window.contentView = view
      view.layoutSubtreeIfNeeded()
      let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
      view.cacheDisplay(in: view.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: ".build/" + name + ".png"))
    }
    try render("preview", AnyView(Dashboard(app: app)), NSSize(width: 420, height: 244))
    try render(
      "Modes", AnyView(ModeOptions(selection: .constant(.auto), close: {})),
      NSSize(width: 330, height: 176))
    try render(
      "Copy",
      AnyView(
        HStack {
          CopyIndicator(copied: false)
          CopyIndicator(copied: true)
        }.padding(8).background(Color(white: 0.105))), NSSize(width: 84, height: 46))
    let size = NSSize(width: 554, height: 554)
    for page in Panel.allCases {
      try render(page.rawValue, AnyView(PanelView(app: app, initial: page)), size)
    }
    let samples = [
      "I’ll send the revised itinerary after lunch.",
      "Can we move the design review to Friday at ten? I’d like to walk through the new model picker together.",
      "Thanks for the update!",
    ]
    for sample in samples.reversed() { app.recents.add(sample) }
    try render("History", AnyView(PanelView(app: app, initial: .recents)), size)
  }
}

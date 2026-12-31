import Darwin
import SwiftUI

@main struct Stress {
  @MainActor static func main() {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
      Task { @MainActor in
        do {
          try await run(delegate)
          exit(0)
        } catch {
          print("FAIL", error)
          exit(1)
        }
      }
    }
    withExtendedLifetime(delegate) { app.run() }
  }

  static func measure(_ label: String, _ ms: Double = 0, _ result: String = "") {
    var info = task_vm_info_data_t()
    var n = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
    let ok = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n)
      }
    }
    precondition(ok == KERN_SUCCESS)
    print(
      [
        label, String(ms), String(info.phys_footprint), String(info.ledger_phys_footprint_peak),
        String(info.resident_size), String(info.resident_size_peak),
        Data(result.utf8).base64EncodedString(),
      ].joined(separator: "\t"))
    fflush(stdout)
  }

  @MainActor static func run(_ app: App) async throws {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1])
    let names = try String(contentsOf: dir.appendingPathComponent("ids"), encoding: .utf8).split(
      separator: "\n"
    ).map(String.init)
    measure("open")
    let window = NSApp.windows.first { $0.title == "Cricket" }!
    let hud = NSApp.windows.compactMap { $0 as? FloatingPanel }.first!
    app.mode = .auto
    app.paste = false
    app.rewrite = false
    app.commands = false
    app.pack = ""
    app.language = "en"
    app.vocabulary = "Cricket, TinyASR"
    func pause(_ ms: Int) async throws { try await Task.sleep(for: .milliseconds(ms)) }
    @MainActor func play(_ id: String) async throws {
      let wav = dir.appendingPathComponent(id + ".wav")
      let path = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString + ".wav")
      try FileManager.default.copyItem(at: wav, to: path)
      defer { try? FileManager.default.removeItem(at: path) }
      let start = ProcessInfo.processInfo.systemUptime
      app.transcribe(path)
      while app.busy { try await pause(1) }
      if id == "silence" {
        precondition(app.status.contains("No speech"))
      } else if app.language == "fr" && app.status.contains("No speech") {
      } else if app.status != "Saved in Recents" {
        throw Failure(app.status)
      }
      measure(
        id, (ProcessInfo.processInfo.systemUptime - start) * 1000,
        app.recents.entries.first?.text ?? "")
    }
    app.recording = true
    for i in 0..<28 {
      app.samples = Array(app.samples.dropFirst()) + [Double(i % 9) / 10]
      app.level = app.samples.last!
      hud.refresh()
      try await pause(40)
    }
    app.recording = false
    measure("wave")
    for name in names { try await play(name) }
    precondition(app.recents.entries.count == 30)
    try await pause(2000)
    measure("idle")
    if ProcessInfo.processInfo.environment["STRESS_MENUS"] != nil {
      let chooser = NSHostingView(rootView: ModeOptions(selection: .constant(.auto), close: {}))
      let preview = NSPanel(
        contentRect: NSRect(x: 0, y: 0, width: 330, height: 176),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      preview.contentView = chooser
      preview.center()
      preview.orderFrontRegardless()
      for _ in 0..<3 {
        for mode in FloatMode.allCases {
          app.mode = mode
          autoreleasepool {
            for item in app.floatingMenu().items.prefix(3) {
              precondition(item.image?.tiffRepresentation != nil)
            }
          }
          try await pause(400)
        }
      }
      preview.orderOut(nil)
      preview.contentView = nil
      app.mode = .auto
      measure("menus")
    }
    window.performClose(nil)
    try await pause(300)
    measure("closed")
    for pass in 0..<Int(CommandLine.arguments[2])! {
      for name in names { try await play(name) }
      precondition(app.recents.entries.count == 30)
      measure("pass-\(pass+1)")
    }
    try await play("long")
    try await play("silence")
    app.show()
    try await pause(350)
    measure("reopened")
    if FileManager.default.fileExists(atPath: dir.appendingPathComponent("fr-de.tzf").path) {
      for _ in 0..<3 {
        app.pack = dir.appendingPathComponent("fr-de.tzf").path
        app.language = "fr"
        try await play(names[0])
        app.pack = ""
        app.language = "en"
        try await play(names[0])
      }
    }
    measure("switched")
    try await exerciseScreens(app)
    try await play("long")
    try await pause(2000)
    measure("end")
  }
}

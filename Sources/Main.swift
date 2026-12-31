import AppKit

@main
struct Cricket {
  @MainActor static func main() async throws {
    if CommandLine.arguments.dropFirst().elementsEqual(["--check-paste"]) {
      print(CGPreflightPostEventAccess() ? "Auto-Paste allowed" : "Auto-Paste needs approval")
      return
    }
    if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--test" {
      precondition(
        Commands.apply("My signature!", rules: "my signature => Best,\\nAlex") == "Best,\nAlex")
      precondition(
        Commands.apply("Hello, new paragraph next line.", rules: "") == "Hello\n\nnext line.")
      let engine = Engine()
      let clip = URL(fileURLWithPath: CommandLine.arguments[2])
      let text = try await engine.recognize(clip, pack: "", language: "en", vocabulary: "Cricket")
      print(text)
      guard text.lowercased().contains("dictation") else { throw Failure("Speech test failed") }
      return
    }
    let app = NSApplication.shared
    let delegate = App(historyURL: Recents.location)
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
  }
}

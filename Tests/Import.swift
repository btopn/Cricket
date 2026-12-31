import AppKit

@main struct ImportTest {
  @MainActor static func main() async throws {
    _ = NSApplication.shared
    let defaults = UserDefaults.standard
    let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let model = root.appendingPathComponent("Local pack 🎙.tzf")
    let audio = root.appendingPathComponent("speech.wav")
    if CommandLine.arguments[2] == "restore" {
      let restored = App()
      precondition(restored.pack == model.path && restored.language == "en")
      let result = try await restored.engine.recognize(
        audio, pack: restored.pack, language: restored.language, vocabulary: "")
      precondition(!result.isEmpty)
      print("Restored imported pack and transcribed audio after relaunch")
      return
    }

    let suite = UUID().uuidString
    let isolated = UserDefaults(suiteName: suite)!
    defer { isolated.removePersistentDomain(forName: suite) }
    for text in ["Seraphina, San José", "Cricket, TinyASR", ""] {
      isolated.removeObject(forKey: "removedSampleVocabulary")
      isolated.set(text, forKey: "vocabulary")
      precondition(App.initialVocabulary(in: isolated) == (text == "Cricket, TinyASR" ? "" : text))
    }
    isolated.set("Cricket, TinyASR", forKey: "vocabulary")
    precondition(App.initialVocabulary(in: isolated) == "Cricket, TinyASR")
    print("Vocabulary migration passed")

    let app = App()
    let source = Bundle.main.resourceURL!.appendingPathComponent(SpeechPack.bundled)
    try FileManager.default.copyItem(at: source, to: model)
    let baseline = try await app.engine.recognize(audio, pack: "", language: "en", vocabulary: "")
    app.language = "uk"
    let codes = try await app.importModel(at: model)
    precondition(codes == ["en", "ru", "uk"] && app.language == "uk" && app.pack == model.path)
    if CommandLine.arguments.count > 3 {
      let other = URL(fileURLWithPath: CommandLine.arguments[3])
      let languages = try await app.importModel(at: other)
      precondition(languages == ["fr", "de"] && app.language == "fr" && app.pack == other.path)
      print("French/German pack selected and unsupported language replaced")
    }
    app.language = "fr"
    _ = try await app.importModel(at: model)
    precondition(app.language == "en" && defaults.string(forKey: "pack") == model.path)
    for name in ["missing.tzf", "broken.tzf", "wrong.txt", "empty.tzf"] {
      let bad = root.appendingPathComponent(name)
      if name != "missing.tzf" {
        try (name == "empty.tzf" ? Data() : Data("invalid pack".utf8)).write(to: bad)
      }
      do {
        _ = try await app.importModel(at: bad)
        fatalError("Accepted invalid model")
      } catch {
        precondition(app.pack == model.path && app.language == "en")
      }
    }
    let result = try await app.engine.recognize(
      audio, pack: app.pack, language: app.language, vocabulary: "")
    precondition(!baseline.isEmpty && baseline == result)
    print("Imported file matched bundled transcription. Invalid imports retained the selection.")
  }
}

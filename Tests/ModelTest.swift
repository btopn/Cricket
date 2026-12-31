import Foundation

@main struct ModelTest {
  static func main() async throws {
    let engine = Engine()
    let packs = SpeechPack.all
    precondition(packs.count == 38 && Set(packs.map(\.id)).count == 38)
    let bundled = packs.first { $0.id == SpeechPack.bundled }!
    let langs = try await engine.languages(at: bundled.file)
    print(bundled.id, langs)
    precondition(langs == bundled.languages)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    for id in ["fr-de.tzf", "en-fa.tzf"] {
      let pack = packs.first { $0.id == id }!
      let transfer = ModelTransfer(id: id)
      let local = try await pack.install(in: directory, engine: engine) { percent in
        precondition((0...100).contains(percent))
        transfer.advance(to: percent)
      }
      precondition(transfer.percent == 100)
      let codes = try await engine.languages(at: local)
      print(id, codes, SpeechPack.size(local)!)
      precondition(pack.languages.allSatisfy(codes.contains))
    }
  }
}

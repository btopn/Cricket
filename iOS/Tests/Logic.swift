import Foundation

// Runs anywhere Swift does: bash iOS/Tests/logic.sh
final class Field: TextTarget {
  var text: String
  var window = 10_000
  var wholeDocument = false
  init(_ text: String = "") { self.text = text }
  var textBefore: String? {
    let line =
      wholeDocument
      ? text[...] : text.split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
    return String(line.suffix(window))
  }
  func insert(_ text: String) { self.text += text }
  func deleteBackward() { if !text.isEmpty { text.removeLast() } }
}

@main struct Logic {
  static func main() throws {
    typing()
    spacing()
    try waves()
    print("Live typing, spacing and recording files passed")
  }

  static func typing() {
    for (window, whole) in [(10_000, false), (5, false), (10_000, true)] {
      let field = Field("Note: ")
      field.window = window
      field.wholeDocument = whole
      var draft = LiveDraft()
      for next in [
        "Lets", "Let's meet", "Let’s meet at 8", "Let’s meet at eight. 👩‍👩‍👧", "One\n\n", "One\n\nTwo",
        "Café",
      ] {
        precondition(draft.replace(with: next, in: field), next)
        precondition(field.text == "Note: " + next, field.text)
      }
      precondition(draft.replace(with: "", in: field) && field.text == "Note: ")
    }

    // Curled quotes are the editor's doing, not an edit.
    let curled = Field()
    var draft = LiveDraft()
    draft.replace(with: "It's", in: curled)
    curled.text = "It’s"
    precondition(draft.replace(with: "It's on", in: curled) && curled.text == "It’s on")

    // Typing into the draft or moving the cursor ends live edits for good.
    for disturbed in ["Hello there you", "Hel", ""] {
      let field = Field()
      var draft = LiveDraft()
      draft.replace(with: "Hello there", in: field)
      field.text = disturbed
      precondition(!draft.replace(with: "Hello there friend", in: field) && draft.stopped)
      field.text = "Hello there"
      precondition(!draft.replace(with: "", in: field) && field.text == "Hello there")
    }
  }

  static func spacing() {
    for (context, text, expected) in [
      ("Hello", "world", " "), ("Hello ", "world", ""), ("", "world", ""), (nil, "world", ""),
      ("Hello\n", "world", ""), ("Hello", ", world", ""), ("(", "world", ""),
      ("Hello.", "“Hi”", " "), ("@", "cricket", ""), ("Hello", "\n\nNext", ""),
    ] as [(String?, String, String)] {
      precondition(
        LiveDraft.lead(for: text, after: context) == expected, "\(context ?? "nil") + \(text)")
    }
  }

  static func waves() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).wav")
    defer { try? FileManager.default.removeItem(at: url) }
    let file = try WaveFile(url)
    try file.append([0, 1, -1, 32767])
    // A reader following the recording sees the samples before the sizes are final.
    let partial = try Data(contentsOf: url)
    precondition(partial.count == 44 + 8)
    try file.append([-32768])
    try file.close()
    let data = try Data(contentsOf: url)
    func number(_ offset: Int) -> Int {
      (0..<4).reduce(0) { $0 | Int(data[offset + $1]) << (8 * $1) }
    }
    precondition(data.prefix(4).elementsEqual("RIFF".utf8) && number(4) == data.count - 8)
    precondition(data[36..<40].elementsEqual("data".utf8) && number(40) == 10)
    precondition(number(24) == 16000 && file.samples == 5)
    precondition(Array(data.suffix(4)) == [0xFF, 0x7F, 0x00, 0x80])
  }
}

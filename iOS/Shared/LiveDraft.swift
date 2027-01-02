import Foundation

protocol TextTarget: AnyObject {
  var textBefore: String? { get }
  func insert(_ text: String)
  func deleteBackward()
}

// The text Cricket has put in someone's document. Every revision first checks
// that the cursor still follows that text, and stops for good if it doesn't.
// It is the iPhone counterpart of LiveTyping on the Mac.
struct LiveDraft {
  private(set) var text = ""
  private(set) var stopped = false

  @discardableResult
  mutating func replace(with next: String, in target: TextTarget) -> Bool {
    guard !stopped else { return false }
    guard text != next else { return true }
    guard Self.follows(text, before: target.textBefore) else {
      stopped = true
      return false
    }
    let common = zip(text, next).prefix { $0 == $1 }.count
    for _ in 0..<(text.count - common) { target.deleteBackward() }
    let tail = String(next.dropFirst(common))
    if !tail.isEmpty { target.insert(tail) }
    text = next
    return true
  }

  // The system hands keyboards a window onto the text before the cursor. It is
  // often cut short, and usually ends at the last line break.
  static func follows(_ text: String, before context: String?) -> Bool {
    if text.isEmpty { return true }
    let context = plain(context ?? "")
    let line = plain(text.split(separator: "\n", omittingEmptySubsequences: false).last ?? "")
    if line.isEmpty { return context.isEmpty || context.hasSuffix("\n") }
    guard !context.isEmpty else { return false }
    let visible = context.split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
    let count = min(line.count, visible.count)
    return count > 0 && line.suffix(count) == visible.suffix(count)
  }

  // Editors may curl quotes after inserting them.
  private static func plain(_ text: some StringProtocol) -> String {
    String(
      text.map { character in
        switch character {
        case "’", "‘": "'"
        case "“", "”": "\""
        case "\u{00A0}": " "
        default: character
        }
      })
  }

  // Keep a dictation from running into the word already on the line.
  static func lead(for text: String, after context: String?) -> String {
    guard let first = text.first, let last = context?.last else { return "" }
    if first.isWhitespace || last.isWhitespace { return "" }
    if first.isPunctuation && !"\"'“‘([¿¡".contains(first) { return "" }
    if "([{“‘\"'/@#_-—".contains(last) { return "" }
    return " "
  }
}

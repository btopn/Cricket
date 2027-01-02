import AVFoundation

struct Failure: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

actor Engine {
  // Steps wait for their slowest task, so stay on the performance cores.
  #if os(iOS)
    private static let threads: UInt32 = 2
  #else
    private static let threads: UInt32 = 4
  #endif
  private var models: OpaquePointer?
  private var loadedPath = ""
  private struct Word: Decodable {
    let text: String
    let join: Bool?
  }

  private struct Event: Decodable {
    let type: String
    let words, open, tail: [Word]?
  }

  // Sessions borrow the pack. End that borrow before switching models or
  // starting the independent full-context transcription.
  private var previewSession: OpaquePointer?
  private var previewID: UUID?

  private func closePreview() {
    if let previewSession { tinyasr_session_free(previewSession) }
    previewSession = nil
    previewID = nil
  }

  func preview(
    _ url: URL, pack: String, language: String, vocabulary: String,
    completeDraft: Bool = false, update: @MainActor @Sendable (String) -> Void
  ) async throws {
    try Task.checkCancellation()
    try prepare(pack: pack)
    closePreview()
    let input = try FileHandle(forReadingFrom: url)
    defer { try? input.close() }
    var error = [CChar](repeating: 0, count: 512)
    guard let session = tinyasr_session_new(models, language, nil, 4, 1, &error, error.count)
    else { throw Failure(String(cString: error)) }
    let id = UUID()
    previewSession = session
    previewID = id
    defer { if previewID == id { closePreview() } }
    tinyasr_session_set_context(session, vocabulary, nil, nil, 0)
    var offset: UInt64?
    var committed = ""
    var previous = ""
    let decoder = JSONDecoder()
    while previewID == id {
      try Task.checkCancellation()
      if offset == nil { offset = try Self.audioOffset(input) }
      guard let position = offset, try input.seekToEnd() >= position + 6400 else {
        try await Task.sleep(for: .milliseconds(100))
        continue
      }
      try input.seek(toOffset: position)
      guard let bytes = try input.read(upToCount: 6400), bytes.count == 6400 else {
        throw Failure("Incomplete live audio")
      }
      offset = position + 6400
      let samples = bytes.withUnsafeBytes { raw in
        raw.bindMemory(to: Int16.self).map { Float($0) / 32768 }
      }
      guard let result = tinyasr_session_push(session, samples, samples.count) else { continue }
      let events = try decoder.decode([Event].self, from: Data(String(cString: result).utf8))
      var draft: String?
      for event in events {
        switch event.type {
        case "commit", "replace":
          if event.type == "replace" { committed = "" }
          Self.append(event.words ?? [], to: &committed)
          if !completeDraft { committed = String(committed.suffix(240)) }
          draft = committed
        case "partial":
          var text = committed
          Self.append(event.open ?? [], to: &text)
          Self.append(event.tail ?? [], to: &text)
          draft = completeDraft ? text : String(text.suffix(240))
        default: break
        }
      }
      if let draft, draft != previous {
        previous = draft
        await update(draft)
      }
    }
    throw Failure("Preview interrupted")
  }

  // AVAudioRecorder writes 16-bit mono PCM. Its WAV lengths are provisional
  // until stop(), so walk the chunk headers and follow only complete samples.
  private static func audioOffset(_ input: FileHandle) throws -> UInt64? {
    try input.seek(toOffset: 0)
    guard let header = try input.read(upToCount: 65536), header.count >= 12 else { return nil }
    guard header.starts(with: "RIFF".utf8), header[8..<12].elementsEqual("WAVE".utf8)
    else { throw Failure("Unexpected recording format") }
    var i = 12
    while i + 8 <= header.count {
      if header[i..<(i + 4)].elementsEqual("data".utf8) { return UInt64(i + 8) }
      let size = header.withUnsafeBytes {
        Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: i + 4, as: UInt32.self)))
      }
      i += 8 + size + size % 2
    }
    if header.count == 65536 { throw Failure("Missing PCM data") }
    return nil
  }

  private static func append(_ words: [Word], to result: inout String) {
    for word in words {
      if !result.isEmpty && word.join != true && !word.text.hasPrefix("\n") { result += " " }
      result += word.text
    }
  }

  func prepare(pack: String) throws {
    let resources = Bundle.main.resourceURL!
    let path = pack.isEmpty ? resources.appendingPathComponent("en-ru-uk.tzf").path : pack
    var error = [CChar](repeating: 0, count: 512)
    if models == nil || path != loadedPath {
      // Keep only one pack resident, including failed switches.
      closePreview()
      tinyasr_free(models)
      models = nil
      loadedPath = ""
      let vad = resources.appendingPathComponent("silero_vad.onnx").path
      guard let next = tinyasr_load_file(path, vad, &error, error.count) else {
        throw Failure("Model load failed. " + String(cString: error))
      }
      models = next
      loadedPath = path
      tinyasr_set_threads(next, Self.threads)
    }
  }

  // Serialize inspection with dictation to avoid loading two packs at once.
  func languages(at url: URL) throws -> [String] {
    try prepare(pack: url.path)
    let codes = (0..<tinyasr_lang_count(models)).compactMap { i in
      tinyasr_lang(models, i).map { String(cString: $0) }
    }
    guard !codes.isEmpty else { throw Failure("No supported languages in this pack.") }
    return codes
  }

  deinit { tinyasr_free(models) }

  func recognize(_ url: URL, pack: String, language: String, vocabulary: String) throws -> String {
    closePreview()
    try prepare(pack: pack)
    var error = [CChar](repeating: 0, count: 512)
    guard let file = tinyasr_file_new(models, language, 4, &error, error.count) else {
      throw Failure(String(cString: error))
    }
    defer { tinyasr_file_free(file) }
    tinyasr_file_set_context(file, vocabulary, nil, nil, 0)
    let audio = try AVAudioFile(forReading: url)
    let format = audio.processingFormat
    guard format.sampleRate == 16000, format.channelCount == 1,
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16000)
    else {
      throw Failure("Expected 16 kHz mono audio.")
    }
    var result = ""
    func drain() throws {
      while let json = tinyasr_file_next(file) {
        let words = try JSONDecoder().decode([Word].self, from: Data(String(cString: json).utf8))
        Self.append(words, to: &result)
      }
    }
    while audio.framePosition < audio.length {
      try audio.read(into: buffer)
      if buffer.frameLength == 0 { break }
      tinyasr_file_push(file, buffer.floatChannelData![0], Int(buffer.frameLength))
      try drain()
    }
    tinyasr_file_finish(file)
    try drain()
    guard !result.isEmpty else {
      throw Failure("No speech detected. Try speaking closer to your mic.")
    }
    return result
  }
}

enum Commands {
  static func apply(_ input: String, rules: String) -> String {
    let trim = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
    for line in rules.split(separator: "\n") {
      let pair = line.components(separatedBy: "=>")
      guard pair.count == 2, !pair[1].trimmingCharacters(in: .whitespaces).isEmpty else { continue }
      if pair[0].trimmingCharacters(in: trim).lowercased()
        == input.trimmingCharacters(in: trim).lowercased()
      {
        return pair[1].trimmingCharacters(in: .whitespaces).replacingOccurrences(
          of: "\\n", with: "\n")
      }
    }
    var text = input
    for (phrase, value) in [
      ("new paragraph", "\n\n"), ("new line", "\n"), ("comma", ", "), ("question mark", "? "),
      ("full stop", ". "),
    ] {
      text = text.replacingOccurrences(
        of: #"(?i)[ \t]*[,.;:!?]?[ \t]*\b"# + phrase + #"\b[.,;:!?]?[ \t]*"#, with: value,
        options: .regularExpression)
    }
    return text.trimmingCharacters(in: .whitespaces)
  }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

struct Rewrite {
  let endpoint, model, token, prompt: String

  // Plain HTTP never leaves this Mac. An iPhone has no local model server, so
  // it may also use one on the same network, such as Ollama on your Mac.
  #if os(iOS)
    private static let place = "local network"
    static func local(_ host: String) -> Bool {
      if host.lowercased().hasSuffix(".local") { return true }
      let parts = host.split(separator: ".", omittingEmptySubsequences: false).map { UInt8($0) }
      guard parts.count == 4, !parts.contains(nil) else { return false }
      switch (parts[0]!, parts[1]!) {
      case (127, _), (10, _), (192, 168), (172, 16...31): return true
      default: return false
      }
    }
  #else
    private static let place = "localhost"
    static func local(_ host: String) -> Bool {
      ["localhost", "127.0.0.1", "[::1]"].contains(host)
    }
  #endif

  func run(_ text: String) async throws -> String {
    guard let url = URL(string: endpoint), let host = url.host, url.user == nil,
      url.scheme == "https" || (url.scheme == "http" && Self.local(host)),
      !model.isEmpty
    else { throw Failure("Set a model and an HTTPS or \(Self.place) endpoint.") }
    var request = URLRequest(url: url, timeoutInterval: 45)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if !token.isEmpty { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "model": model, "stream": false,
      "messages": [["role": "system", "content": prompt], ["role": "user", "content": text]],
    ])
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let (data, response) = try await session.data(for: request, delegate: NoRedirect())
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard status == 200 else { throw Failure("Rewrite failed (HTTP \(status)).") }
    struct Reply: Decodable {
      struct Choice: Decodable {
        struct Message: Decodable { let content: String }
        let message: Message
      }
      let choices: [Choice]
    }
    guard
      let output = try JSONDecoder().decode(Reply.self, from: data).choices.first?.message.content,
      !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { throw Failure("Empty model reply.") }
    return output
  }
}

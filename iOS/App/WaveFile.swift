import Foundation

// 16 kHz mono PCM in the same layout AVAudioRecorder writes on the Mac. The
// engine follows the file while it grows, so samples go to disk unbuffered.
final class WaveFile {
  static let rate = 16000
  let url: URL
  private let handle: FileHandle
  private(set) var samples = 0

  init(_ url: URL) throws {
    self.url = url
    try Self.header(bytes: 0).write(to: url)
    handle = try FileHandle(forWritingTo: url)
    try handle.seekToEnd()
  }

  func append(_ values: [Int16]) throws {
    guard !values.isEmpty else { return }
    try handle.write(contentsOf: values.withUnsafeBytes { Data($0) })
    samples += values.count
  }

  func close() throws {
    try handle.seek(toOffset: 0)
    try handle.write(contentsOf: Self.header(bytes: samples * 2))
    try handle.close()
  }

  private static func header(bytes: Int) -> Data {
    var data = Data()
    func put(_ text: String) { data.append(contentsOf: text.utf8) }
    func put(_ value: Int, _ width: Int) {
      for i in 0..<width { data.append(UInt8((value >> (8 * i)) & 0xFF)) }
    }
    put("RIFF")
    put(36 + bytes, 4)
    put("WAVEfmt ")
    put(16, 4)
    put(1, 2)
    put(1, 2)
    put(rate, 4)
    put(rate * 2, 4)
    put(2, 2)
    put(16, 2)
    put("data")
    put(bytes, 4)
    return data
  }
}

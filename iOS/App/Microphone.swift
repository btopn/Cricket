import AVFAudio
import UIKit

// Holds the audio session that keeps Cricket running behind the keyboard. Until
// record(to:) is called, every buffer is dropped without being converted,
// measured or stored.
final class Microphone: @unchecked Sendable {
  // Called on the main actor when iOS takes the microphone away.
  @MainActor var lost: (() -> Void)?

  private let lock = NSLock()
  private var engine: AVAudioEngine?
  private var file: WaveFile?
  private var converter: AVAudioConverter?
  private var power = 0.0
  private var measured = 0
  private var failed = false
  private var observers: [NSObjectProtocol] = []

  private static let output = AVAudioFormat(
    commonFormat: .pcmFormatInt16, sampleRate: Double(WaveFile.rate), channels: 1,
    interleaved: true)!

  @MainActor private(set) var isOpen = false

  @MainActor func open() throws {
    guard !isOpen else { return }
    #if targetEnvironment(simulator)
      if Replay.url != nil {
        // Stands in for the audio session that keeps a real iPhone listening.
        _ = UIApplication.shared.beginBackgroundTask(withName: "Replay")
        isOpen = true
        return
      }
    #endif
    let session = AVAudioSession.sharedInstance()
    // Music keeps playing, and headphones stay in their high quality mode
    // because the iPhone's own microphone does the listening.
    try session.setCategory(
      .playAndRecord, mode: .default,
      options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
    try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
    try session.setActive(true)
    do { try startEngine() } catch {
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
      throw error
    }
    isOpen = true
    watch()
  }

  @MainActor func close() {
    guard isOpen else { return }
    isOpen = false
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    stopEngine()
    _ = lock.withLock { () -> WaveFile? in
      defer { file = nil }
      return file
    }
    try? AVAudioSession.sharedInstance().setActive(
      false, options: .notifyOthersOnDeactivation)
  }

  @MainActor func record(to url: URL) throws {
    let next = try WaveFile(url)
    lock.withLock {
      file = next
      failed = false
      power = 0
      measured = 0
    }
    #if targetEnvironment(simulator)
      Replay.feed { [weak self] samples in self?.store(samples) ?? false }
    #endif
  }

  // Audio arrives in tenths of a second. Waiting for one more buffer keeps the
  // end of the last word.
  @MainActor func finish() async throws {
    try? await Task.sleep(for: .milliseconds(130))
    guard let done = detach() else { return }
    try done.close()
    if lock.withLock({ failed }) { throw Failure("Couldn’t save the recording. Check free space.") }
  }

  @MainActor func cancel() { try? detach()?.close() }

  private func detach() -> WaveFile? {
    lock.withLock {
      defer { file = nil }
      return file
    }
  }

  var elapsed: Double {
    lock.withLock { Double(file?.samples ?? 0) / Double(WaveFile.rate) }
  }

  // Loudness since the last reading, on the same scale as the Mac's meter.
  func level() -> Double {
    lock.withLock {
      defer {
        power = 0
        measured = 0
      }
      guard measured > 0 else { return -1 }
      let decibels = 10 * log10(max(1e-9, power / Double(measured)))
      return max(0, min(1, (decibels + 55) / 50))
    }
  }

  private func startEngine() throws {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0,
      let converter = AVAudioConverter(from: format, to: Self.output)
    else { throw Failure("No microphone is available.") }
    lock.withLock { self.converter = converter }
    input.installTap(onBus: 0, bufferSize: 1600, format: format) { [weak self] buffer, _ in
      self?.take(buffer)
    }
    engine.prepare()
    do { try engine.start() } catch {
      input.removeTap(onBus: 0)
      throw Failure("Couldn’t start the microphone.")
    }
    self.engine = engine
  }

  private func stopEngine() {
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
  }

  private func take(_ buffer: AVAudioPCMBuffer) {
    let active = lock.withLock { file == nil ? nil : converter }
    guard let active else { return }
    let ratio = Self.output.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
    guard let result = AVAudioPCMBuffer(pcmFormat: Self.output, frameCapacity: capacity) else {
      return
    }
    var consumed = false
    let status = active.convert(to: result, error: nil) { _, state in
      if consumed {
        state.pointee = .noDataNow
        return nil
      }
      consumed = true
      state.pointee = .haveData
      return buffer
    }
    guard status != .error, result.frameLength > 0, let data = result.int16ChannelData else {
      return
    }
    _ = store(Array(UnsafeBufferPointer(start: data[0], count: Int(result.frameLength))))
  }

  // False once the recording has ended.
  private func store(_ samples: [Int16]) -> Bool {
    lock.withLock {
      guard let file else { return false }
      do { try file.append(samples) } catch { failed = true }
      for sample in samples {
        let value = Double(sample) / 32768
        power += value * value
      }
      measured += samples.count
      return true
    }
  }

  @MainActor private func watch() {
    let center = NotificationCenter.default
    observers = [
      center.addObserver(
        forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
      ) { [weak self] note in
        let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
        MainActor.assumeIsolated { self?.lost?() }
      },
      center.addObserver(
        forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated { self?.lost?() }
      },
      // Plugging in a microphone changes the hardware format mid-session.
      center.addObserver(
        forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main
      ) { [weak self] note in
        let changed = note.object as? AVAudioEngine
        MainActor.assumeIsolated {
          guard let self, self.isOpen, changed === self.engine else { return }
          self.stopEngine()
          do { try self.startEngine() } catch { self.lost?() }
        }
      },
    ]
  }
}

#if targetEnvironment(simulator)
  // The simulator on a build machine has no microphone. Tests speak through a file.
  enum Replay {
    static let url = ProcessInfo.processInfo.environment["CRICKET_REPLAY"].map {
      URL(fileURLWithPath: $0)
    }

    static func feed(_ store: @escaping ([Int16]) -> Bool) {
      guard let url, let data = try? Data(contentsOf: url), data.count > 44 else { return }
      let samples = data.dropFirst(44).withUnsafeBytes { raw in
        (0..<raw.count / 2).map { raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self) }
      }
      Task.detached {
        var position = 0
        while true {
          let next = min(samples.count, position + 1600)
          let chunk =
            position < next ? Array(samples[position..<next]) : [Int16](repeating: 0, count: 1600)
          guard store(chunk) else { return }
          position = next
          try? await Task.sleep(for: .milliseconds(100))
        }
      }
    }
  }
#endif

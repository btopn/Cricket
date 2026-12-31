import AppKit
import Darwin

@main struct HistorySoak {
  static func footprint() -> Double {
    var r = rusage_info_current()
    let status = withUnsafeMutablePointer(to: &r) { pointer in
      pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
        proc_pid_rusage(getpid(), RUSAGE_INFO_CURRENT, $0)
      }
    }
    precondition(status == 0)
    return Double(r.ri_phys_footprint) / 1e6
  }

  @MainActor static func main() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let file = folder.appending(path: "history.sqlite")
    defer { try? FileManager.default.removeItem(at: folder) }
    var now = Date()
    let store = Recents(url: file, visible: false, clock: { now })
    store.change(to: .week)
    print("Simulated day,Footprint MB,Database bytes")
    for day in 1...12 {
      for i in 1...1000 {
        now.addTimeInterval(86.4)
        let result = autoreleasepool {
          store.add(
            "Day \(day) item \(i) — Can we move the design review to Friday at ten? I’d like to walk through the new model picker together."
          )
        }
        precondition(result && store.entries.isEmpty && store.issue == nil)
        if i.isMultiple(of: 100) { await Task.yield() }
      }
      store.setVisible(true)
      precondition(store.entries.count == 30 && store.hasOlder)
      store.older()
      precondition(store.entries.count == 30 && store.hasNewer)
      store.setVisible(false)
      try await Task.sleep(for: .milliseconds(50))
      print(
        String(
          format: "%d,%.3f,%d", day, footprint(),
          try file.resourceValues(forKeys: [.fileSizeKey]).fileSize!))
    }
    now.addTimeInterval(1)
    store.setVisible(true)
    var count = 0
    while true {
      count += store.entries.count
      if !store.hasOlder { break }
      store.older()
    }
    precondition(count == 7000)
    now.addTimeInterval(7 * 86400)
    store.refresh()
    precondition(store.entries.isEmpty)
    store.close()
  }
}

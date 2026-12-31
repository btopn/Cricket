import Foundation

@main struct RetentionTests {
  @MainActor static func main() async throws {
    let root = URL(fileURLWithPath: CommandLine.arguments[1])
    let file = root.appendingPathComponent("archive.sqlite")
    var time = Date(timeIntervalSince1970: 1_700_000_000)
    func open() -> Recents { Recents(url: file, clock: { time }) }
    let mode = CommandLine.arguments[2]
    if mode == "kill" || mode == "quit" {
      let store = open()
      for i in 0..<200 { store.add("session marker \(i)") }
      precondition(store.entries.count == 30 && store.entries.first?.text == "session marker 199")
      precondition(!FileManager.default.fileExists(atPath: file.path))
      if mode == "kill" { kill(getpid(), SIGKILL) }
      store.close()
      precondition(store.entries.isEmpty)
      return
    }
    if mode == "restart" {
      let store = open()
      precondition(store.policy == .session && store.entries.isEmpty)
      precondition(!FileManager.default.fileExists(atPath: file.path))
      return
    }
    if mode == "restore" {
      let store = open()
      precondition(store.policy == .forever && store.entries.first?.text == "relaunch")
      store.change(to: .session)
      store.add("session marker")
      store.close()
      precondition(open().entries.isEmpty && open().policy == .session)
      return
    }
    var store = open()
    precondition(store.entries.isEmpty)
    for policy in Retention.allCases {
      guard let seconds = policy.duration else { continue }
      store.change(to: policy)
      let text = "Unicode 🎙️\nα\u{0}β 'hello'"
      store.add(text)
      store.close()
      time.addTimeInterval(seconds - 1)
      store = open()
      precondition(
        store.issue == nil && store.policy == policy && store.entries.first?.text == text)
      time.addTimeInterval(1)
      store.refresh()
      precondition(store.entries.isEmpty)
      store.add("expired at restart")
      store.close()
      time.addTimeInterval(seconds)
      store = open()
      precondition(store.entries.isEmpty)
    }
    store.change(to: .forever)
    store.setVisible(false)
    for i in 0..<1000 { store.add("line \(i)") }
    precondition(store.entries.isEmpty)
    store.setVisible(true)
    time.addTimeInterval(12 * 86400)
    store.refresh()
    precondition(store.entries.count == 30 && store.entries.first?.text == "line 999")
    var seen: [Int64] = []
    repeat {
      seen += store.entries.map(\.id)
      if !store.hasOlder { break }
      store.older()
    } while true
    precondition(Set(seen).count == 1000 && seen.count == 1000)
    while store.hasNewer { store.newer() }
    precondition(store.entries.first?.text == "line 999")
    print(
      "Archive bytes for 1,000 short dictations",
      try file.resourceValues(forKeys: [.fileSizeKey]).fileSize!)
    store.add("today")
    store.change(to: .week)
    precondition(store.entries.map(\.text) == ["today"])
    time.addTimeInterval(7 * 86400)
    store.change(to: .forever)
    precondition(store.entries.isEmpty)
    store.add("erase me")
    store.clear()
    store.close()
    store = open()
    precondition(store.entries.isEmpty)
    store.change(to: .hour)
    store.add("live timer")
    time.addTimeInterval(3599.8)
    store.refresh()
    time.addTimeInterval(0.3)
    try await Task.sleep(for: .milliseconds(700))
    precondition(store.entries.isEmpty)
    store.change(to: .forever)
    store.add("relaunch")
    print("Retention boundaries, timer, paging and deletion passed")
  }
}

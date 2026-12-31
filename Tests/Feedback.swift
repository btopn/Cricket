import SwiftUI

// Exercise the transient effects without copying to the real pasteboard.
// Track the kernel high-water mark so even a single expensive frame is caught.
@MainActor private final class FeedbackState: ObservableObject {
  @Published var copied = false
  @Published var showing = false
  var presented = false
}

private struct FeedbackFixture: View {
  @ObservedObject var state: FeedbackState
  var body: some View {
    VStack {
      CopyIndicator(copied: state.copied)
      Spacer()
      Text("Floating control")
        .panelTip(isPresented: $state.showing, width: 330) {
          ModeOptions(selection: .constant(.auto)) { state.showing = false }
            .onAppear { state.presented = true }
            .onDisappear { state.presented = false }
        }
    }
    .padding(20)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .panelTipHost()
  }
}

extension Lifecycle {
  static func peak() -> Double {
    var usage = rusage_info_current()
    let status = withUnsafeMutablePointer(to: &usage) {
      $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
        proc_pid_rusage(getpid(), RUSAGE_INFO_CURRENT, $0)
      }
    }
    precondition(status == 0)
    return Double(usage.ri_lifetime_max_phys_footprint) / 1e6
  }

  @MainActor static func checkFeedback(in window: NSWindow) async {
    let state = FeedbackState()
    window.contentView = NSHostingView(rootView: FeedbackFixture(state: state))
    try? await Task.sleep(for: .milliseconds(350))
    let initial = peak()
    state.copied = true
    try? await Task.sleep(for: .milliseconds(1500))
    state.copied = false
    try? await Task.sleep(for: .milliseconds(500))
    let afterCopy = peak()
    state.showing = true
    try? await Task.sleep(for: .milliseconds(800))
    precondition(state.presented)
    state.showing = false
    try? await Task.sleep(for: .milliseconds(300))
    precondition(!state.presented)
    print("Feedback peak MB before / copy / picker", initial, afterCopy, peak())
    precondition(peak() - initial < 50, "Large graphics allocation during copy or preview")
  }
}

import LocalAuthentication
import SwiftUI

private let biometry: String = {
  let context = LAContext()
  _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
  return context.biometryType == .touchID ? "Touch ID" : "Face ID"
}()

struct RecentsActions: View {
  @ObservedObject var recents: Recents
  @Binding var clear: Bool
  var body: some View {
    if recents.protected && !recents.locked && !recents.authenticating {
      Button {
        recents.lock()
      } label: {
        Image(systemName: "lock.fill").font(.system(size: 14))
          .frame(width: SilverButton.height, height: SilverButton.height).controlSurface()
      }.buttonStyle(.plain).accessibilityLabel("Lock Recents")
    }
    if !recents.entries.isEmpty && !recents.authenticating {
      Button("Clear all") { clear = true }.buttonStyle(SilverButton())
        .confirmationDialog(
          "Delete all dictations in Recents?", isPresented: $clear, titleVisibility: .visible
        ) {
          Button("Clear history", role: .destructive) { recents.clear() }
        }
    }
  }
}

struct RecentsView: View {
  @ObservedObject var app: DictationSession
  @ObservedObject var recents: Recents
  @State private var changeProtection = false
  @State private var pending: Retention?
  @State private var copied: Int64?
  @State private var copyCount = 0

  private var warning: String {
    "Only the \(biometry) currently set up on this iPhone can unlock Recents. Changing it or erasing this iPhone can permanently lock you out. There’s no passcode fallback. Clipboard copies, dates and earlier backups are outside this lock."
  }

  var body: some View {
    VStack(spacing: 12) {
      if let message = recents.issue {
        Text(message).font(.system(size: 14)).foregroundStyle(.orange)
          .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
      }
      if recents.locked || recents.authenticating {
        empty(
          "lock.fill", recents.authenticating ? "Waiting for \(biometry)…" : "Recents is locked"
        ) {
          if !recents.authenticating {
            Button("Unlock Recents") { recents.authenticate(.unlock) }
              .buttonStyle(SilverButton(height: 44)).padding(.top, 8)
          }
        }
      } else {
        if recents.entries.isEmpty {
          empty("waveform", "No dictations yet") {
            Explanation("Your dictations will appear here.")
          }
        } else {
          list
        }
        settings
      }
    }
    .onAppear {
      recents.setVisible(true)
      if recents.locked { recents.authenticate(.unlock) }
    }
    .onChange(of: recents.locked) { _, locked in if locked { pending = nil } }
    .onDisappear { recents.setVisible(false) }
    .task(id: copyCount) {
      guard copied != nil else { return }
      try? await Task.sleep(for: .seconds(1.5))
      if !Task.isCancelled { copied = nil }
    }
  }

  private func empty<Content: View>(
    _ symbol: String, _ title: String, @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(spacing: 10) {
      Image(systemName: symbol).font(.system(size: 36, weight: .light)).foregroundStyle(.secondary)
        .padding(.bottom, 4)
      Text(title).font(.system(size: 20, weight: .semibold))
      content()
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var list: some View {
    ScrollView {
      LazyVStack(spacing: 10) {
        ForEach(recents.entries) { entry in
          HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
              Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                .font(.footnote).foregroundStyle(.secondary)
              Text(entry.text).font(.system(size: 16)).lineSpacing(3).textSelection(.enabled)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button {
              app.copy(entry.text)
              copyCount += 1
              copied = entry.id
            } label: {
              CopyIndicator(copied: copied == entry.id)
            }.buttonStyle(.plain)
              .accessibilityLabel(copied == entry.id ? "Copied" : "Copy transcript")
          }.surface()
        }
        if recents.hasOlder || recents.hasNewer {
          HStack {
            Button("← Newer") { recents.newer() }.disabled(!recents.hasNewer)
              .opacity(recents.hasNewer ? 1 : 0.4)
            Spacer()
            Button("Older →") { recents.older() }.disabled(!recents.hasOlder)
              .opacity(recents.hasOlder ? 1 : 0.4)
          }.buttonStyle(SilverButton()).padding(.top, 4)
        }
      }.padding(.horizontal, 16).padding(.bottom, 12)
    }.id(recents.entries.first?.id).scrollIndicators(.hidden)
  }

  private func select(_ policy: Retention) {
    guard !recents.locked, !recents.authenticating, policy != recents.policy else { return }
    if recents.entries.isEmpty
      || (recents.policy != .session
        && (policy == .forever || (policy.duration ?? 0) >= (recents.policy.duration ?? .infinity)))
    {
      recents.change(to: policy)
    } else {
      pending = policy
    }
  }

  private var consequence: String {
    if pending == .session {
      return
        "Delete all saved dictations now? Future dictations will stay in memory until Cricket closes."
    }
    return recents.policy == .session
      ? "Clear this session’s dictations and keep future ones for the selected period?"
      : "Permanently delete dictations older than the new limit?"
  }

  private var settings: some View {
    VStack(spacing: 8) {
      SwitchRow(
        icon: recents.protected ? "lock.fill" : "lock.open", title: "Lock Recents",
        detail:
          "Encrypt existing and new transcripts with a \(biometry)–only key on this iPhone. Recents locks when you close it or leave Cricket. Turn off the lock before changing \(biometry).",
        value: Binding(get: { recents.protected }, set: { _ in changeProtection = true }))
      Divider()
      Row(
        icon: "clock.arrow.circlepath", title: "Keep",
        detail:
          "Until Cricket closes keeps the last 30 dictations in memory. iOS can close Cricket in the background at any time, which clears them. Other options save transcripts on this iPhone for the time you choose."
      ) {
        ChoiceMenu(
          title: "Keep dictations", options: Retention.allCases,
          selection: Binding(get: { recents.policy }, set: select), name: { $0.label })
      }
    }
    .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8)
    .background(alignment: .top) { Divider() }
    .alert(
      recents.protected ? "Turn off encryption?" : "Encrypt and lock Recents?",
      isPresented: $changeProtection
    ) {
      Button(recents.protected ? "Turn off" : "Encrypt Recents") {
        recents.authenticate(recents.protected ? .disable : .enable)
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(
        recents.protected
          ? "After authentication, existing and future dictations in Recents will be readable without unlocking."
          : warning)
    }
    .alert(
      pending?.label ?? "",
      isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
      presenting: pending
    ) { next in
      Button("Change and delete", role: .destructive) { recents.change(to: next) }
      Button("Cancel", role: .cancel) {}
    } message: { _ in
      Text(consequence)
    }
  }
}

import SwiftUI

// The strip above the keys. Words on the left, the black control on the right.
struct VoiceBar: View {
  static let height: CGFloat = 54
  @ObservedObject var link: VoiceLink
  @Environment(\.accessibilityReduceMotion) private var reduced

  private enum Face: Hashable { case idle, note, draft, listening, working, offer, undo }
  private var recording: Bool { link.status.phase == .recording }
  private var face: Face {
    if recording { return link.showsDraft ? .draft : .listening }
    if link.status.active { return .working }
    if !link.note.isEmpty { return .note }
    if link.canUndo { return .undo }
    return link.offer != nil ? .offer : .idle
  }

  var body: some View {
    HStack(spacing: 10) {
      ZStack(alignment: .leading) {
        content.id(face).transition(
          reduced ? .opacity : .opacity.combined(with: .offset(y: 5)))
      }.frame(maxWidth: .infinity, alignment: .leading)
      if recording && link.mode == .dot {
        Button("Discard") { link.discard() }.buttonStyle(.plain)
          .font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
          .frame(height: 44).contentShape(Rectangle())
      }
      VoicePill(
        mode: link.mode, samples: link.status.samples, recording: recording,
        processing: link.processingSince, discarding: link.discarding,
        toggle: link.toggle, discard: link.discard)
    }
    .padding(.leading, 12).padding(.trailing, 8).frame(height: Self.height)
    .animation(reduced ? nil : .smooth(duration: 0.24), value: face)
  }

  @ViewBuilder private var content: some View {
    switch face {
    case .idle:
      Button {
        link.open("home")
      } label: {
        HStack(spacing: 8) {
          Mark(width: 27)
          Text("Tap to speak").font(.system(size: 15)).foregroundStyle(.secondary)
        }.frame(height: 44).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityLabel("Open Cricket")
    case .note:
      Text(link.note).font(.system(size: 14, weight: .medium)).lineLimit(2)
        .foregroundStyle(.secondary)
    case .draft:
      LiveCaption(draft: link.status.draft, size: 15, lines: 2, centered: false)
        .frame(height: 44)
    case .listening:
      TimelineView(.periodic(from: .now, by: 1)) { context in
        HStack(spacing: 8) {
          Text("Listening").fontWeight(.medium)
          Text(clock(max(0, Int(context.date.timeIntervalSince1970 - link.status.started))))
            .monospacedDigit().foregroundStyle(.secondary)
        }.font(.system(size: 15))
      }
    case .working:
      Text(link.status.phase == .rewriting ? "Rewriting…" : "Transcribing…")
        .font(.system(size: 15, weight: .medium)).foregroundStyle(.secondary)
    case .offer:
      HStack(spacing: 10) {
        Button("Insert") { link.insertOffer() }.buttonStyle(SilverButton(height: 32))
          .accessibilityLabel("Insert last dictation")
        Text(link.offer?.text ?? "").font(.system(size: 14)).lineLimit(1)
          .foregroundStyle(.secondary)
      }
    case .undo:
      Button {
        link.undo()
      } label: {
        Label("Undo", systemImage: "arrow.uturn.backward")
      }.buttonStyle(SilverButton(height: 32)).accessibilityLabel("Undo dictation")
    }
  }
}

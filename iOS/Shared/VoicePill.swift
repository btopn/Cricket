import SwiftUI
import UIKit

// The Mac's floating control, sized for a thumb. It lives at the top of the
// keyboard and stays black in every appearance.
struct VoicePill: View {
  static let height: CGFloat = 36
  static let wide: CGFloat = 152

  let mode: FloatMode
  let samples: [Double]
  let recording: Bool
  let processing: Double?
  let discarding: Bool
  let toggle: () -> Void
  let discard: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced

  private var active: Bool { recording || processing != nil || discarding }
  private var expanded: Bool { mode.expanded(active: active) }
  private var level: Double { samples.last ?? 0 }

  var body: some View {
    ZStack {
      if expanded {
        Signal(
          samples: samples.isEmpty ? [0, 0] : samples, recording: recording,
          processing: processing, compact: true,
          discardTarget: discarding ? -(Self.wide / 2 - 19) / 1.15 : nil
        )
        .frame(width: 124, height: Self.height)
        .scaleEffect(1.15)
        .offset(x: active ? 0 : -10)
        .accessibilityHidden(true)
        .transition(.opacity)
      }
      HStack(spacing: 0) {
        if expanded && (recording || discarding) {
          Button(action: discard) {
            BinIcon(open: discarding).scaleEffect(1.12)
              .frame(width: 44, height: 50).contentShape(Rectangle())
          }.accessibilityLabel("Discard recording").disabled(discarding)
            .transition(.opacity)
          Spacer(minLength: 0)
        } else if expanded {
          Spacer(minLength: 0)
        }
        Button(action: toggle) {
          glyph.frame(width: expanded ? 44 : 50, height: 50).contentShape(Rectangle())
        }
        .accessibilityLabel(recording ? "Finish dictation" : "Start dictation")
        .disabled(processing != nil || discarding)
        .opacity(expanded && (processing != nil || discarding) ? 0 : 1)
      }.padding(.horizontal, expanded ? -2 : -7)
    }
    .buttonStyle(PillPress())
    .foregroundStyle(Color(white: 0.92))
    .frame(width: expanded ? Self.wide : Self.height, height: Self.height)
    .background { shell }
    .contentShape(Capsule())
    .animation(reduced ? nil : .spring(duration: 0.34, bounce: 0.24), value: expanded)
    .animation(reduced ? nil : .easeOut(duration: 0.16), value: recording)
    .environment(\.colorScheme, .dark)
  }

  @ViewBuilder private var shell: some View {
    let rim = Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.8)
    if #available(iOS 26, *) {
      Capsule().fill(
        LinearGradient(
          colors: [Color(white: 0.07).opacity(0.62), .black.opacity(0.84)],
          startPoint: .top, endPoint: .bottom)
      )
      .glassEffect(.regular.tint(.black.opacity(0.94)), in: Capsule())
      .overlay(rim)
    } else {
      Capsule().fill(Color(white: 0.045)).overlay(rim)
    }
  }

  @ViewBuilder private var glyph: some View {
    if recording && expanded {
      RoundedRectangle(cornerRadius: 2.5).frame(width: 12, height: 12)
    } else if recording {
      Circle().fill(Color.recordRed).frame(width: 12, height: 12)
        .scaleEffect(reduced ? 1 : 1 + level * 0.5)
        .animation(reduced ? nil : .smooth(duration: 0.1), value: level)
    } else if processing != nil {
      ProgressView().controlSize(.small).tint(Color(white: 0.92))
    } else {
      ZStack {
        Circle().strokeBorder(lineWidth: 1.8).frame(width: 18, height: 18)
        Circle().frame(width: 9, height: 9)
      }
    }
  }
}

private struct PillPress: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.55 : 1)
  }
}

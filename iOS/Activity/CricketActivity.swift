import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main struct CricketWidgets: WidgetBundle {
  var body: some Widget {
    DictationActivity()
    DictationControl()
  }
}

struct DictationControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "CricketDictation") {
      ControlWidgetButton(action: StartDictation()) {
        Label("Start Dictation", systemImage: "waveform")
      }
    }
    .displayName("Start Dictation")
    .description("Opens Cricket and starts listening.")
  }
}

struct DictationActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: DictationAttributes.self) { context in
      Card(state: context.state)
        .padding(.horizontal, 18).padding(.vertical, 16)
        .activityBackgroundTint(Color(white: 0.045))
        .activitySystemActionForegroundColor(.white)
        .environment(\.colorScheme, .dark)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          HStack(spacing: 7) {
            Mark(width: 24)
            Text("Cricket").font(.system(size: 16, weight: .semibold)).tracking(-0.4)
          }.padding(.leading, 4)
        }
        DynamicIslandExpandedRegion(.trailing) {
          Clock(state: context.state).padding(.trailing, 4)
        }
        DynamicIslandExpandedRegion(.bottom) {
          Controls(state: context.state).padding(.top, 8)
        }
      } compactLeading: {
        Mark(width: 21).padding(.leading, 2)
      } compactTrailing: {
        switch context.state.phase {
        case .recording: Clock(state: context.state).frame(maxWidth: 42)
        case .processing: Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold))
        case .ready: Dot(color: .orange, size: 7).padding(.trailing, 4)
        }
      } minimal: {
        switch context.state.phase {
        case .recording: Dot(color: .recordRed, size: 9)
        default: Mark(width: 19)
        }
      }
      .keylineTint(Color(white: 0.5))
    }
  }
}

private struct Dot: View {
  let color: Color
  let size: CGFloat
  var body: some View { Circle().fill(color).frame(width: size, height: size) }
}

private struct Clock: View {
  let state: DictationAttributes.ContentState
  var body: some View {
    switch state.phase {
    case .recording:
      Text(
        timerInterval: state.started...state.started.addingTimeInterval(3600), countsDown: false
      )
      .font(.system(size: 15, weight: .medium)).monospacedDigit()
      .multilineTextAlignment(.trailing).frame(maxWidth: 64, alignment: .trailing)
    case .processing:
      Text("Transcribing…").font(.system(size: 14)).foregroundStyle(.secondary)
    case .ready:
      HStack(spacing: 6) {
        Dot(color: .orange, size: 6)
        Text("Mic ready")
      }.font(.system(size: 14)).foregroundStyle(.secondary)
    }
  }
}

private struct Card: View {
  let state: DictationAttributes.ContentState
  var body: some View {
    VStack(spacing: 14) {
      HStack(spacing: 8) {
        Mark(width: 26)
        Text("Cricket").font(.system(size: 17, weight: .semibold)).tracking(-0.5)
        Spacer()
        Clock(state: state)
      }
      Controls(state: state)
    }.foregroundStyle(Color(white: 0.92))
  }
}

private struct Controls: View {
  let state: DictationAttributes.ContentState

  var body: some View {
    HStack(spacing: 14) {
      if state.phase == .recording {
        Button(intent: DiscardDictation()) {
          Image(systemName: "trash").font(.system(size: 16, weight: .medium))
            .frame(width: 44, height: 44).background(.white.opacity(0.13), in: Circle())
        }.accessibilityLabel("Discard recording")
        bars
        Button(intent: FinishDictation()) {
          RoundedRectangle(cornerRadius: 3).fill(.black).frame(width: 14, height: 14)
            .frame(width: 44, height: 44).background(Color(white: 0.94), in: Circle())
        }.accessibilityLabel("Finish dictation")
      } else if state.phase == .processing {
        bars
      } else {
        Text("Tap the black button on the Cricket keyboard to dictate.")
          .font(.system(size: 14)).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    }.buttonStyle(.plain).frame(minHeight: 44)
  }

  private var bars: some View {
    HStack(spacing: 4) {
      ForEach(0..<19, id: \.self) { index in
        let level = state.samples.indices.contains(index) ? state.samples[index] : 0
        Capsule().frame(width: 3, height: 4 + 28 * level)
      }
    }.opacity(state.phase == .recording ? 1 : 0.5)
      .frame(maxWidth: .infinity).frame(height: 36)
      .animation(.smooth(duration: 0.4), value: state.samples)
      .accessibilityHidden(true)
  }
}

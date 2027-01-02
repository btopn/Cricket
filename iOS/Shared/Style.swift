import SwiftUI

extension UIColor {
  static func neutral(dark: CGFloat, light: CGFloat) -> UIColor {
    UIColor { UIColor(white: $0.userInterfaceStyle == .dark ? dark : light, alpha: 1) }
  }
  static let cricketBackground = neutral(dark: 0.055, light: 0.955)
  static let cricketCard = neutral(dark: 0.105, light: 1)
}

struct SilverButton: ButtonStyle {
  static let height: CGFloat = 34
  var height = Self.height
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 14, weight: .semibold)).lineLimit(1)
      .padding(.horizontal, 15).frame(height: height)
      .controlSurface()
      .contentShape(Capsule()).opacity(configuration.isPressed ? 0.6 : 1)
  }
}

extension View {
  @ViewBuilder func controlSurface() -> some View {
    if #available(iOS 26, *) {
      self.foregroundStyle(.black)
        .glassEffect(.regular.tint(.white.opacity(0.94)).interactive(), in: Capsule())
        .overlay(
          Capsule().strokeBorder(.black.opacity(0.10), lineWidth: 0.75).allowsHitTesting(false))
    } else {
      self.foregroundStyle(.black).background(Color(white: 0.94), in: Capsule())
        .overlay(Capsule().strokeBorder(.black.opacity(0.12)).allowsHitTesting(false))
    }
  }

  func surface(_ padding: CGFloat = 16) -> some View {
    self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(uiColor: .cricketCard), in: RoundedRectangle(cornerRadius: 20))
      .overlay(
        RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.07))
          .allowsHitTesting(false))
  }

  func insetField() -> some View {
    self.textFieldStyle(.plain).padding(.horizontal, 13).padding(.vertical, 11)
      .background(
        Color(uiColor: .neutral(dark: 0.065, light: 0.965)), in: RoundedRectangle(cornerRadius: 12)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.11))
          .allowsHitTesting(false))
  }
}

struct Mark: View {
  var width: CGFloat = 25
  var body: some View {
    Image("Mark").renderingMode(.template).resizable().scaledToFit()
      .frame(width: width, height: width * 0.8).accessibilityHidden(true)
  }
}

func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }

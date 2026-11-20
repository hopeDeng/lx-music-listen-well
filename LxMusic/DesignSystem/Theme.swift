import SwiftUI

enum LxTheme {
  // 语义色由活动主题（LxThemeManager.current）驱动；token 缺失或主题未装配时
  // 回退到原静态配色，保证旧视图始终可用。
  static var bg: Color {
    LxThemeManager.current.color("c-app-background") ?? dynamic(dark: 0x08080D, light: 0xF5F5FA)
  }
  static var surface: Color {
    LxThemeManager.current.color("c-content-background") ?? dynamic(dark: 0x16161F, light: 0xFFFFFF)
  }
  static var surface2: Color {
    LxThemeManager.current.color("c-main-background") ?? dynamic(dark: 0x1D1D29, light: 0xECECF4)
  }
  static let tabBar = dynamic(dark: 0x09090E, light: 0xFFFFFF)
  static let line = dynamicAlpha(dark: 0xFFFFFF, darkAlpha: 0.07, light: 0x000000, lightAlpha: 0.09)
  static let fill = dynamicAlpha(dark: 0xFFFFFF, darkAlpha: 0.07, light: 0x000000, lightAlpha: 0.05)

  static var text: Color {
    LxThemeManager.current.color("c-font") ?? dynamic(dark: 0xECEEF5, light: 0x14151F)
  }
  static var dim: Color {
    LxThemeManager.current.color("c-font-label") ?? dynamic(dark: 0x8E91A6, light: 0x5D6076)
  }
  static var faint: Color {
    LxThemeManager.current.color("c-font-placeholder") ?? dynamic(dark: 0x5C5F72, light: 0x9AA0B4)
  }

  static var violet: Color {
    LxThemeManager.current.color("c-primary") ?? dynamic(dark: 0x8B5CF6, light: 0x7C4AF0)
  }
  static let blue = dynamic(dark: 0x5B8CFF, light: 0x3E6BF0)
  static let cyan = dynamic(dark: 0x2EE6C8, light: 0x0FAE9B)
  static let pink = dynamic(dark: 0xFF5C7C, light: 0xE6456A)
  static let orange = dynamic(dark: 0xFF9F45, light: 0xE07E22)

  // Kept as the legacy accent name used across feature views.
  static var red: Color { violet }

  static let shadow = dynamicAlpha(dark: 0x000000, darkAlpha: 0.5, light: 0x000000, lightAlpha: 0.14)
  static let glowViolet = dynamicAlpha(dark: 0x8B5CF6, darkAlpha: 0.24, light: 0x7C4AF0, lightAlpha: 0.12)
  static let glowCyan = dynamicAlpha(dark: 0x2EE6C8, darkAlpha: 0.13, light: 0x0FAE9B, lightAlpha: 0.10)

  static let cornerRadius: CGFloat = 16
  static let coverRadius: CGFloat = 14
  static let pagePadding: CGFloat = 20
  static let rowSpacing: CGFloat = 12

  static var secondaryBackground: Color { surface }
  static var groupedBackground: Color { bg }

  static var gradient: LinearGradient {
    LinearGradient(
      colors: [violet, blue, cyan],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }

  static var placeholderGradients: [LinearGradient] {
    [
      LinearGradient(colors: [Color(hex: 0x8B5CF6), Color(hex: 0x2EE6C8)], startPoint: .topLeading, endPoint: .bottomTrailing),
      LinearGradient(colors: [Color(hex: 0x667EEA), Color(hex: 0x764BA2)], startPoint: .topLeading, endPoint: .bottomTrailing),
      LinearGradient(colors: [Color(hex: 0xFA709A), Color(hex: 0xFEE140)], startPoint: .topLeading, endPoint: .bottomTrailing),
      LinearGradient(colors: [Color(hex: 0x43E97B), Color(hex: 0x38F9D7)], startPoint: .topLeading, endPoint: .bottomTrailing),
      LinearGradient(colors: [Color(hex: 0x4FACFE), Color(hex: 0x00F2FE)], startPoint: .topLeading, endPoint: .bottomTrailing),
      LinearGradient(colors: [Color(hex: 0xF97316), Color(hex: 0xFACC15)], startPoint: .topLeading, endPoint: .bottomTrailing),
      LinearGradient(colors: [Color(hex: 0xFF6B6B), Color(hex: 0xC44569)], startPoint: .topLeading, endPoint: .bottomTrailing),
      LinearGradient(colors: [Color(hex: 0x30CFD0), Color(hex: 0x330867)], startPoint: .topLeading, endPoint: .bottomTrailing),
    ]
  }

  static func placeholderGradient(for seed: String) -> LinearGradient {
    let gradients = placeholderGradients
    let index = abs(seed.hashValue) % gradients.count
    return gradients[index]
  }

  static var glow: some View {
    ZStack {
      bg
      RadialGradient(
        colors: [glowViolet, .clear],
        center: UnitPoint(x: 0.12, y: -0.05),
        startRadius: 0,
        endRadius: 360
      )
      RadialGradient(
        colors: [glowCyan, .clear],
        center: UnitPoint(x: 0.95, y: -0.04),
        startRadius: 0,
        endRadius: 320
      )
    }
  }

  private static func dynamic(dark: UInt, light: UInt) -> Color {
    Color(uiColor: UIColor { trait in
      UIColor(hexValue: trait.userInterfaceStyle == .dark ? dark : light)
    })
  }

  private static func dynamicAlpha(
    dark: UInt,
    darkAlpha: CGFloat,
    light: UInt,
    lightAlpha: CGFloat
  ) -> Color {
    Color(uiColor: UIColor { trait in
      let isDark = trait.userInterfaceStyle == .dark
      return UIColor(hexValue: isDark ? dark : light)
        .withAlphaComponent(isDark ? darkAlpha : lightAlpha)
    })
  }
}

private extension UIColor {
  convenience init(hexValue: UInt) {
    self.init(
      red: CGFloat((hexValue >> 16) & 0xFF) / 255,
      green: CGFloat((hexValue >> 8) & 0xFF) / 255,
      blue: CGFloat(hexValue & 0xFF) / 255,
      alpha: 1
    )
  }
}

extension Color {
  init(hex: UInt, alpha: Double = 1) {
    self.init(
      .sRGB,
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255,
      opacity: alpha
    )
  }
}

extension View {
  func lxPagePadding() -> some View {
    padding(.horizontal, LxTheme.pagePadding)
  }

  func lxCard(padding: CGFloat = 14) -> some View {
    self
      .padding(padding)
      .background(LxTheme.surface)
      .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .stroke(LxTheme.line, lineWidth: 1)
      )
  }

  func lxScreenBackground() -> some View {
    background(LxTheme.glow.ignoresSafeArea())
  }
}

enum LxLayout {
  static let designWidth: CGFloat = 390

  static func scale(_ value: CGFloat, width: CGFloat) -> CGFloat {
    min(max(width / designWidth, 0.85), 1.4) * value
  }
}

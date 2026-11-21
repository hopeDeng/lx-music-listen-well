import Foundation

/// 复刻 M/theme/themes/index.ts:120-122 与 IsHideBgDark.tsx：
/// autoTheme + 系统暗色 → 强制 black；hideBgDark 仅对暗色主题生效。
enum ThemeDecision {
  static func resolvedID(requested: String, autoTheme: Bool, systemDark: Bool) -> String {
    autoTheme && systemDark ? "black" : requested
  }

  static func hideBackgroundImage(isDarkTheme: Bool, hideBgDark: Bool) -> Bool {
    isDarkTheme && hideBgDark
  }
}

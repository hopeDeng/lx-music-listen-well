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

  /// 界面明暗完全由主题决定（与 mobile 一致），不随系统外观，
  /// 否则深色系统 + 亮色主题会出现深色底配深灰字而看不清。
  static func prefersDarkAppearance(isDarkTheme: Bool) -> Bool {
    isDarkTheme
  }
}

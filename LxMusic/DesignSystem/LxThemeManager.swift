import SwiftUI

/// 活动主题管理器：从 LxSettings 读取 `theme.id`，解析 LxThemeCatalog 中的
/// 原始主题为 LxActiveTheme，供 SwiftUI 环境对象与旧静态 LxTheme 桥接使用。
@MainActor
final class LxThemeManager: ObservableObject {
  @Published private(set) var active: LxActiveTheme {
    didSet { Self.snapshot = active }
  }
  @Published private(set) var effectiveID = ""
  private let settings: LxSettings
  private var isDarkSystem = false

  init(settings: LxSettings) {
    self.settings = settings
    let id = ThemeDecision.resolvedID(
      requested: settings.string("theme.id"),
      autoTheme: settings.bool("common.isAutoTheme"),
      systemDark: false
    )
    effectiveID = id
    let raw = LxThemeCatalog.raw(id: id) ?? LxThemeCatalog.raw(id: "green") ?? Self.fallbackRaw
    active = LxActiveTheme(raw: raw)
    Self.snapshot = active
  }

  func systemAppearanceChanged(isDark: Bool) {
    isDarkSystem = isDark
    let resolved = ThemeDecision.resolvedID(
      requested: settings.string("theme.id"),
      autoTheme: settings.bool("common.isAutoTheme"),
      systemDark: isDark
    )
    effectiveID = resolved
    let raw = LxThemeCatalog.raw(id: resolved) ?? LxThemeCatalog.raw(id: "green") ?? Self.fallbackRaw
    active = LxActiveTheme(raw: raw)
  }

  func settingsChanged() {
    systemAppearanceChanged(isDark: isDarkSystem)
  }

  var shouldHideBackgroundImage: Bool {
    ThemeDecision.hideBackgroundImage(
      isDarkTheme: active.isDark,
      hideBgDark: settings.bool("theme.hideBgDark")
    )
  }

  func apply(id: String) {
    settings.set("theme.id", id)
    systemAppearanceChanged(isDark: isDarkSystem)
  }

  func color(_ token: String, fallback: Color = .gray) -> Color {
    active.color(token) ?? fallback
  }

  // MARK: - 静态桥接（供旧 LxTheme 静态色读取）

  /// 非隔离快照：写入仅发生在 MainActor（init/apply），读取供非隔离的
  /// LxTheme 静态计算属性使用。主题切换时由 didSet 同步更新。
  nonisolated(unsafe) private static var snapshot: LxActiveTheme?

  /// 当前活动主题的非隔离访问点；未装配时回退 green（目录缺失时用内置兜底）。
  nonisolated static var current: LxActiveTheme {
    snapshot ?? LxActiveTheme(raw: LxThemeCatalog.raw(id: "green") ?? fallbackRaw)
  }

  /// themes.json 不可用时的最小 green 兜底（值取自 Resources/themes.json）。
  nonisolated private static var fallbackRaw: LxRawTheme {
    LxRawTheme(
      id: "green",
      name: "绿意盎然",
      isDark: false,
      isCustom: false,
      config: .init(
        themeColors: [
          "c-primary": "rgb(77, 175, 124)",
          "c-850": "rgb(66,66,66)",
          "c-450": "rgb(155,155,155)",
          "c-primary-light-1000": "rgb(255,255,255)",
          "c-primary-light-600-alpha-700": "rgba(209, 234, 221, 0.30)",
        ],
        extInfo: [
          "c-app-background": "var(c-primary-light-600-alpha-700)",
          "c-main-background": "rgba(255, 255, 255, 1)",
        ]
      )
    )
  }
}
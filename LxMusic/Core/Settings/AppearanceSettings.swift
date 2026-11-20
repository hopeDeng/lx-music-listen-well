import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
  case system
  case light
  case dark

  var id: String { rawValue }

  var title: String {
    switch self {
    case .system: return "跟随系统"
    case .light: return "亮色"
    case .dark: return "暗色"
    }
  }

  var colorScheme: ColorScheme? {
    switch self {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }
}

@MainActor
final class AppearanceSettings: ObservableObject {
  static let storageKey = "appearance.theme"

  @Published var theme: AppTheme {
    didSet { defaults.set(theme.rawValue, forKey: Self.storageKey) }
  }

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    let stored = defaults.string(forKey: Self.storageKey) ?? ""
    theme = AppTheme(rawValue: stored) ?? .system
  }
}

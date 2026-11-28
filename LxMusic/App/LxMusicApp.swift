import SwiftUI
import UIKit

@main
struct LxMusicApp: App {
  @StateObject private var container = AppContainer()

  init() {
    Self.configureAppearance()
  }

  var body: some Scene {
    WindowGroup {
      RootView(container: container)
        .environmentObject(container.library)
        .environmentObject(container.favorites)
        .environmentObject(container.localMusic)
        .environmentObject(container.downloads)
        .environmentObject(container.appearance)
        .environmentObject(container.sleepTimer)
        .environmentObject(container.dislike)
        .environmentObject(container.settings)
        .environmentObject(container.i18n)
        .environmentObject(container.themeManager)
        .environmentObject(container.versionModel)
        .environment(\.onlineCoverResolver, container.coverResolver)
    }
  }

  private static func configureAppearance() {
    let appearance = UINavigationBarAppearance()
    appearance.configureWithTransparentBackground()
    appearance.titleTextAttributes = [.foregroundColor: UIColor.label]
    appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.label]

    let navigationBar = UINavigationBar.appearance()
    navigationBar.standardAppearance = appearance
    navigationBar.scrollEdgeAppearance = appearance
    navigationBar.compactAppearance = appearance
    navigationBar.tintColor = .label
    navigationBar.isTranslucent = true

    UITableView.appearance().backgroundColor = .clear
  }
}

import SwiftUI

@main
struct LxMusicApp: App {
  @StateObject private var container = AppContainer()

  var body: some Scene {
    WindowGroup {
      RootView(container: container)
    }
  }
}

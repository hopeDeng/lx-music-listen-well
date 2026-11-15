import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @StateObject private var playback: PlaybackController

  init(container: AppContainer) {
    self.container = container
    _playback = StateObject(
      wrappedValue: PlaybackController(
        player: container.player,
        sources: container.sourceManager
      )
    )
  }

  var body: some View {
    NavigationView {
      LibraryView(container: container, playback: playback)
        .navigationTitle("歌单")
        .toolbar {
          NavigationLink(destination: SettingsView(
            container: container,
            sourceManager: container.sourceManager
          )) {
            Image(systemName: "gearshape")
          }
        }
    }
    .safeAreaInset(edge: .bottom) {
      MiniPlayerView(player: container.player)
    }
    .task {
      await container.sourceManager.loadScript()
    }
  }
}

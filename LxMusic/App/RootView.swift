import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @StateObject private var playback: PlaybackController
  @StateObject private var search: SearchViewModel
  @StateObject private var leaderboard: LeaderboardViewModel

  init(container: AppContainer) {
    self.container = container
    _playback = StateObject(
      wrappedValue: PlaybackController(
        player: container.player,
        sources: container.sourceManager
      )
    )
    _search = StateObject(
      wrappedValue: SearchViewModel(service: container.onlineService)
    )
    _leaderboard = StateObject(
      wrappedValue: LeaderboardViewModel(service: container.onlineService)
    )
  }

  var body: some View {
    TabView {
      NavigationView {
        LibraryView(container: container, playback: playback)
          .navigationTitle("音乐库")
      }
      .tabItem {
        Label("音乐库", systemImage: "music.note.list")
      }

      NavigationView {
        SearchView(
          viewModel: search,
          playback: playback,
          songListService: container.onlineService
        )
      }
      .tabItem {
        Label("搜索", systemImage: "magnifyingglass")
      }

      NavigationView {
        LeaderboardView(viewModel: leaderboard, playback: playback)
      }
      .tabItem {
        Label("排行榜", systemImage: "chart.bar")
      }

      NavigationView {
        SettingsView(container: container, sourceManager: container.sourceManager)
      }
      .tabItem {
        Label("设置", systemImage: "gearshape")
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

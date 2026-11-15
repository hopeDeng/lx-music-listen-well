import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController
  @StateObject private var search: SearchViewModel
  @StateObject private var leaderboard: LeaderboardViewModel
  @State private var isPlayerPresented = false

  init(container: AppContainer) {
    self.container = container
    _playback = ObservedObject(wrappedValue: container.playback)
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
          .safeAreaInset(edge: .bottom) { miniPlayer }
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
        .safeAreaInset(edge: .bottom) { miniPlayer }
      }
      .tabItem {
        Label("搜索", systemImage: "magnifyingglass")
      }

      NavigationView {
        LeaderboardView(viewModel: leaderboard, playback: playback)
          .safeAreaInset(edge: .bottom) { miniPlayer }
      }
      .tabItem {
        Label("排行榜", systemImage: "chart.bar")
      }

      NavigationView {
        SettingsView(container: container, sourceManager: container.sourceManager)
          .safeAreaInset(edge: .bottom) { miniPlayer }
      }
      .tabItem {
        Label("设置", systemImage: "gearshape")
      }
    }
    .task {
      await container.sourceManager.loadScript()
    }
    .fullScreenCover(isPresented: $isPlayerPresented) {
      NowPlayingView(playback: playback, player: container.player)
    }
  }

  private var miniPlayer: some View {
    MiniPlayerView(player: container.player, playback: playback) {
      isPlayerPresented = true
    }
  }
}

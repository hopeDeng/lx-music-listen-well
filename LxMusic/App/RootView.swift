import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController
  @EnvironmentObject private var downloads: DownloadService
  @EnvironmentObject private var appearance: AppearanceSettings
  @StateObject private var search: SearchViewModel
  @StateObject private var leaderboard: LeaderboardViewModel
  @StateObject private var home: HomeViewModel

  @State private var route: Route?
  @State private var isPlayerPresented = false
  @State private var showQueue = false

  private enum Route: Hashable {
    case search
    case leaderboard
    case mine
  }

  init(container: AppContainer) {
    self.container = container
    _playback = ObservedObject(wrappedValue: container.playback)
    _search = StateObject(
      wrappedValue: SearchViewModel(service: container.onlineService)
    )
    _leaderboard = StateObject(
      wrappedValue: LeaderboardViewModel(service: container.onlineService)
    )
    _home = StateObject(
      wrappedValue: HomeViewModel(
        songListService: container.onlineService,
        boardService: container.onlineService
      )
    )
  }

  var body: some View {
    ZStack {
      LxTheme.glow.ignoresSafeArea()

      VStack(spacing: 0) {
        NavigationView {
          HomeView(
            viewModel: home,
            playback: playback,
            songListService: container.onlineService,
            boardService: container.onlineService,
            onSearch: openSearch,
            onLeaderboard: { route = .leaderboard },
            onSongListPlaza: openSongListPlaza,
            onProfile: { route = .mine }
          )
          .navigationBarHidden(true)
          .background(routes)
        }
        .navigationViewStyle(.stack)

        if container.player.current != nil {
          MiniPlayerView(
            player: container.player,
            playback: playback,
            onTap: { isPlayerPresented = true },
            onQueue: { showQueue = true }
          )
        }
      }
    }
    .overlay(alignment: .top) {
      if let toast = downloads.toast {
        Text(toast)
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(LxTheme.text)
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .background(LxTheme.surface2.opacity(0.96))
          .clipShape(Capsule())
          .overlay(Capsule().stroke(LxTheme.line, lineWidth: 1))
          .padding(.top, 8)
          .transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(.easeInOut(duration: 0.2), value: downloads.toast)
    .preferredColorScheme(appearance.theme.colorScheme)
    .environment(\.lyricService, container.lyricService)
    .environment(\.onlineSourceService, container.onlineService)
    .task {
      await container.sourceManager.loadScript()
    }
    .alert("出错了", isPresented: Binding(
      get: { playback.errorMessage != nil },
      set: { if !$0 { playback.errorMessage = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(playback.errorMessage ?? "")
    }
    .fullScreenCover(isPresented: $isPlayerPresented) {
      NowPlayingView(playback: playback, player: container.player)
    }
    .sheet(isPresented: $showQueue) {
      PlayerQueueSheet(playback: playback)
    }
  }

  @ViewBuilder
  private var routes: some View {
    NavigationLink(
      destination: SearchView(
        viewModel: search,
        playback: playback,
        songListService: container.onlineService
      )
      .navigationBarHidden(true),
      tag: Route.search,
      selection: $route
    ) {
      EmptyView()
    }

    NavigationLink(
      destination: LeaderboardView(viewModel: leaderboard, playback: playback)
        .navigationBarHidden(true),
      tag: Route.leaderboard,
      selection: $route
    ) {
      EmptyView()
    }

    NavigationLink(
      destination: MineView(container: container, playback: playback)
        .navigationBarHidden(true),
      tag: Route.mine,
      selection: $route
    ) {
      EmptyView()
    }
  }

  private func openSearch(_ query: String) {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    search.prepare(query: text)
    route = .search
    guard !text.isEmpty else { return }
    Task { await search.search() }
  }

  private func openSongListPlaza() {
    search.prepareSongList()
    route = .search
  }
}

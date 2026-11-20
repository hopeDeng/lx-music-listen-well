import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController
  @EnvironmentObject private var downloads: DownloadService
  @EnvironmentObject private var appearance: AppearanceSettings

  @State private var isPlayerPresented = false
  @State private var showQueue = false

  init(container: AppContainer) {
    self.container = container
    _playback = ObservedObject(wrappedValue: container.playback)
  }

  var body: some View {
    DrawerTabShell(
      container: container,
      onOpenPlayer: { isPlayerPresented = true },
      onOpenQueue: { showQueue = true }
    )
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
      NowPlayingView(playback: playback, player: container.player, sourceManager: container.sourceManager)
    }
    .sheet(isPresented: $showQueue) {
      PlayerQueueSheet(playback: playback)
    }
  }
}
import SwiftUI
import UIKit

struct RootView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController
  @ObservedObject private var versionModel: VersionCheckModel
  @EnvironmentObject private var downloads: DownloadService
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var settings: LxSettings
  @Environment(\.scenePhase) private var scenePhase

  /// 真实系统外观：UIScreen 是全局屏幕对象，不受本视图 preferredColorScheme
  /// 覆盖影响，供 autoTheme 判断用；@Environment(\.colorScheme) 现在是主题明暗。
  private var realSystemIsDark: Bool {
    UIScreen.main.traitCollection.userInterfaceStyle == .dark
  }

  @State private var isPlayerPresented = false
  @State private var showQueue = false
  @State private var showPact = false
  @State private var showFreeAlert = false
  @State private var showAbout = false
  @State private var jumpListToken = 0

  init(container: AppContainer) {
    self.container = container
    _playback = ObservedObject(wrappedValue: container.playback)
    _versionModel = ObservedObject(wrappedValue: container.versionModel)
  }

  var body: some View {
    DrawerTabShell(
      container: container,
      onOpenPlayer: { isPlayerPresented = true },
      onOpenQueue: { showQueue = true },
      onAbout: { showAbout = true },
      onJumpList: { jumpListToken += 1 },
      jumpListRequest: jumpListToken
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
    .overlay(alignment: .top) {
      if let toast = versionModel.toast {
        Text(toast)
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(LxTheme.text)
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .background(LxTheme.surface2.opacity(0.96))
          .clipShape(Capsule())
          .overlay(Capsule().stroke(LxTheme.line, lineWidth: 1))
          .padding(.top, 8)
          .task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            versionModel.toast = nil
          }
      }
    }
    .overlay(alignment: .top) {
      if let toast = playback.toast {
        Text(i18n.t(toast))
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(LxTheme.text)
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .background(LxTheme.surface2.opacity(0.96))
          .clipShape(Capsule())
          .overlay(Capsule().stroke(LxTheme.line, lineWidth: 1))
          .padding(.top, 8)
          .transition(.move(edge: .top).combined(with: .opacity))
          .task {
            let id = playback.toastID
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if playback.toastID == id {
              playback.toast = nil
              playback.toastID = nil
            }
          }
      }
    }
    .animation(.easeInOut(duration: 0.2), value: playback.toast)
    .preferredColorScheme(
      ThemeDecision.prefersDarkAppearance(isDarkTheme: themeManager.active.isDark) ? .dark : .light
    )
    .onReceive(container.settings.$revision) { _ in
      themeManager.settingsChanged()
    }
    .onChange(of: scenePhase) { phase in
      if phase == .active {
        themeManager.systemAppearanceChanged(isDark: realSystemIsDark)
      }
    }
    .environment(\.onlineSourceService, container.onlineService)
    .task {
      await container.sourceManager.loadScript()
      if settings.bool("player.startupAutoPlay") {
        playback.startupAutoPlayIfNeeded()
      }
      if settings.bool("player.startupPushPlayDetailScreen"), playback.current != nil {
        isPlayerPresented = true
      }
    }
    .onAppear {
      themeManager.systemAppearanceChanged(isDark: realSystemIsDark)
      if !container.settings.bool("common.isAgreePact") {
        showPact = true
      }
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
      NowPlayingView(
        playback: playback,
        player: container.player,
        sourceManager: container.sourceManager,
        onlineService: container.onlineService
      )
    }
    .sheet(isPresented: $showQueue) {
      PlayerQueueSheet(playback: playback)
    }
    .fullScreenCover(isPresented: $showPact) {
      PactModal(
        onDismiss: { showPact = false },
        onFirstAccept: {
          Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            showFreeAlert = true
          }
        }
      )
    }
    .alert("", isPresented: $showFreeAlert) {
      Button("好的 (OK)") {
        Task { await versionModel.checkUpdate() }
      }
    } message: {
      Text("本软件完全免费且开源，如果你是花钱购买的，请直接给差评！\n\nThis software is free and open source.")
    }
    .sheet(isPresented: $versionModel.showSheet) {
      VersionModal(model: versionModel)
    }
    .sheet(isPresented: $showAbout) {
      AboutView()
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return RootView(container: container)
    .previewEnvironment(container)
}
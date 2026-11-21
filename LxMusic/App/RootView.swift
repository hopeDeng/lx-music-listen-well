import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController
  @ObservedObject private var versionModel: VersionCheckModel
  @EnvironmentObject private var downloads: DownloadService
  @EnvironmentObject private var appearance: AppearanceSettings
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager
  @Environment(\.colorScheme) private var colorScheme

  @State private var isPlayerPresented = false
  @State private var showQueue = false
  @State private var showPact = false
  @State private var showFreeAlert = false
  @State private var showExitConfirm = false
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
      onExit: { showExitConfirm = true },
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
    .preferredColorScheme(appearance.theme.colorScheme)
    .onChange(of: colorScheme) { scheme in
      themeManager.systemAppearanceChanged(isDark: scheme == .dark)
    }
    .onReceive(container.settings.$revision) { _ in
      themeManager.settingsChanged()
    }
    .environment(\.onlineSourceService, container.onlineService)
    .task {
      await container.sourceManager.loadScript()
    }
    .onAppear {
      themeManager.systemAppearanceChanged(isDark: colorScheme == .dark)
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
    .alert(i18n.t("exit_app_tip"), isPresented: $showExitConfirm) {
      Button(i18n.t("common.exit_app"), role: .destructive) {
        _ = UIApplication.shared.perform(Selector(("suspend")))
      }
      Button(i18n.t("cancel"), role: .cancel) {}
    }
    .fullScreenCover(isPresented: $isPlayerPresented) {
      NowPlayingView(playback: playback, player: container.player, sourceManager: container.sourceManager)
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
  }
}
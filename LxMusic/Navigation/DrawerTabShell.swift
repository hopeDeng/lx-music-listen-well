import SwiftUI

/// 导航壳，复刻 Android `src/screens/Home/`：
/// 侧边抽屉（左/右由 `common.drawerLayoutPosition` 决定）+ 横向分页 5 Tab
/// （TabView page 样式）+ 顶部栏（菜单按钮 + 当前 Tab 标题）+ 底部 PlayerBar。
/// 上次所在 Tab 通过 UserDefaults `nav.lastTab` 持久化并在启动时恢复。
struct DrawerTabShell: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  @StateObject private var search: SearchViewModel
  @StateObject private var leaderboard: LeaderboardViewModel

  @AppStorage(LxNavTab.lastTabKey) private var lastTabRaw = 0
  @State private var isDrawerOpen = false

  let onOpenPlayer: () -> Void
  let onOpenQueue: () -> Void
  let onExit: () -> Void
  let onJumpList: () -> Void
  var jumpListRequest: Int = 0

  init(
    container: AppContainer,
    onOpenPlayer: @escaping () -> Void,
    onOpenQueue: @escaping () -> Void,
    onExit: @escaping () -> Void,
    onJumpList: @escaping () -> Void,
    jumpListRequest: Int = 0
  ) {
    self.container = container
    _playback = ObservedObject(wrappedValue: container.playback)
    _search = StateObject(wrappedValue: SearchViewModel(service: container.onlineService))
    _leaderboard = StateObject(wrappedValue: LeaderboardViewModel(service: container.onlineService))
    self.onOpenPlayer = onOpenPlayer
    self.onOpenQueue = onOpenQueue
    self.onExit = onExit
    self.onJumpList = onJumpList
    self.jumpListRequest = jumpListRequest
  }

  private var selectedTab: LxNavTab {
    LxNavTab(rawValue: lastTabRaw) ?? .search
  }

  private var tabSelection: Binding<LxNavTab> {
    Binding(
      get: { selectedTab },
      set: { lastTabRaw = $0.rawValue }
    )
  }

  private var drawerEdge: Edge {
    settings.string("common.drawerLayoutPosition") == "right" ? .trailing : .leading
  }

  var body: some View {
    ZStack(alignment: drawerEdge == .leading ? .leading : .trailing) {
      mainContent

      if isDrawerOpen {
        Color.black.opacity(0.35)
          .ignoresSafeArea()
          .onTapGesture { setDrawer(open: false) }
          .transition(.opacity)

        DrawerMenu(
          selected: selectedTab,
          onSelect: { tab in
            lastTabRaw = tab.rawValue
            setDrawer(open: false)
          },
          onSettings: {
            lastTabRaw = LxNavTab.setting.rawValue
            setDrawer(open: false)
          },
          onExit: {
            setDrawer(open: false)
            onExit()
          }
        )
        .frame(width: min(300, UIScreen.main.bounds.width * 0.78))
        .frame(maxHeight: .infinity)
        .transition(.move(edge: drawerEdge))
      }
    }
    .animation(.easeInOut(duration: 0.25), value: isDrawerOpen)
  }

  // MARK: - 主内容

  private var mainContent: some View {
    VStack(spacing: 0) {
      topBar

      TabView(selection: tabSelection) {
        page {
          SearchView(
            viewModel: search,
            playback: playback,
            songListService: container.onlineService
          )
        }
        .tag(LxNavTab.search)

        page {
          SongListCategoryView(
            service: container.onlineService,
            source: "kw",
            playback: playback
          )
        }
        .tag(LxNavTab.songlist)

        page {
          LeaderboardView(viewModel: leaderboard, playback: playback)
        }
        .tag(LxNavTab.top)

        page {
          MineView(container: container, playback: playback, jumpRequest: jumpListRequest)
        }
        .tag(LxNavTab.love)

        page {
          SettingsView(container: container, sourceManager: container.sourceManager)
        }
        .tag(LxNavTab.setting)
      }
      .tabViewStyle(.page(indexDisplayMode: .never))
      .background(
        PagerScrollConfigurator(enabled: settings.bool("common.homePagination"))
          .frame(width: 0, height: 0)
      )
    }
    .background(LxScreenBackground(player: container.player).ignoresSafeArea())
    .modifier(LxFontShadow())
    .safeAreaInset(edge: .bottom, spacing: 0) {
      LxPlayerBar(
        player: container.player,
        playback: playback,
        onTap: onOpenPlayer,
        onJumpList: {
          lastTabRaw = LxNavTab.love.rawValue
          onJumpList()
        }
      )
    }
  }

  private var topBar: some View {
    HStack(spacing: 12) {
      Button {
        setDrawer(open: true)
      } label: {
        Image(systemName: "line.3.horizontal")
          .font(.system(size: 18, weight: .medium))
          .foregroundColor(themeManager.color("c-font"))
          .frame(width: 36, height: 36)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      Text(i18n.t(selectedTab.titleKey))
        .font(.system(size: 18, weight: .bold))
        .foregroundColor(themeManager.color("c-font"))

      Spacer()

      Button(action: onOpenQueue) {
        Image("QueueList")
          .renderingMode(.template)
          .resizable()
          .scaledToFit()
          .frame(width: 19, height: 19)
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(width: 36, height: 36)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
  }

  /// 每页包一层 NavigationView（stack），保留各 Feature 视图内部的
  /// NavigationLink 详情推送能力；隐藏系统导航栏（各页自带标题栏）。
  private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    NavigationView {
      content()
        .navigationBarHidden(true)
    }
    .navigationViewStyle(.stack)
  }

  private func setDrawer(open: Bool) {
    withAnimation(.easeInOut(duration: 0.25)) {
      isDrawerOpen = open
    }
  }
}
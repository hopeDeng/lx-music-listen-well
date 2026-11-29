import SwiftUI
import UIKit

struct DetailChromeEntry {
  let id: UUID
  let title: String
  let onBack: () -> Void
}

final class DetailChromeState: ObservableObject {
  @Published private(set) var title: String?
  @Published private(set) var onBack: (() -> Void)?
  private var entries: [DetailChromeEntry] = []

  func push(title: String, onBack: @escaping () -> Void) -> UUID {
    let entry = DetailChromeEntry(id: UUID(), title: title, onBack: onBack)
    entries.append(entry)
    applyTop()
    return entry.id
  }

  func remove(id: UUID) {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
    entries.remove(at: index)
    applyTop()
  }

  private func applyTop() {
    let top = entries.last
    title = top?.title
    onBack = top?.onBack
  }
}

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
  @StateObject private var songList: SongListCategoryViewModel
  @StateObject private var leaderboard: LeaderboardViewModel

  @AppStorage(LxNavTab.lastTabKey) private var lastTabRaw = 0
  @State private var isDrawerOpen = false
  @State private var isKeyboardVisible = false
  @StateObject private var detailChrome = DetailChromeState()

  let onOpenPlayer: () -> Void
  let onOpenQueue: () -> Void
  let onAbout: () -> Void
  let onJumpList: () -> Void
  var jumpListRequest: Int = 0

  init(
    container: AppContainer,
    onOpenPlayer: @escaping () -> Void,
    onOpenQueue: @escaping () -> Void,
    onAbout: @escaping () -> Void,
    onJumpList: @escaping () -> Void,
    jumpListRequest: Int = 0
  ) {
    self.container = container
    _playback = ObservedObject(wrappedValue: container.playback)
    _search = StateObject(wrappedValue: SearchViewModel(
      service: container.onlineService,
      artistService: container.onlineService
    ))
    _songList = StateObject(wrappedValue: SongListCategoryViewModel(service: container.onlineService, source: "kw"))
    _leaderboard = StateObject(wrappedValue: LeaderboardViewModel(service: container.onlineService))
    self.onOpenPlayer = onOpenPlayer
    self.onOpenQueue = onOpenQueue
    self.onAbout = onAbout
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

  private var shouldHidePlayerBar: Bool {
    settings.bool("common.autoHidePlayBar") && isKeyboardVisible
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
          onAbout: {
            setDrawer(open: false)
            onAbout()
          }
        )
        .frame(width: min(300, UIScreen.main.bounds.width * 0.78))
        .frame(maxHeight: .infinity)
        .transition(.move(edge: drawerEdge))
      }
    }
    .animation(.easeInOut(duration: 0.25), value: isDrawerOpen)
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
      isKeyboardVisible = true
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
      isKeyboardVisible = false
    }
    .environmentObject(detailChrome)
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
            songListService: container.onlineService,
            artistService: container.onlineService
          )
        }
        .tag(LxNavTab.search)

        page {
          SongListCategoryView(
            viewModel: songList,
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
      if !shouldHidePlayerBar {
        LxPlayerBar(
          player: container.player,
          playback: playback,
          onTap: onOpenPlayer,
          onJumpList: {
            lastTabRaw = LxNavTab.love.rawValue
            onJumpList()
          },
          onOpenQueue: onOpenQueue
        )
      }
    }
  }

  private var platformSourceIDs: [String] {
    switch selectedTab {
    case .search: return search.availableSources
    case .songlist: return SongListCategoryViewModel.sourceIds
    case .top: return LeaderboardViewModel.sources
    default: return []
    }
  }

  private var platformCurrentID: String {
    switch selectedTab {
    case .search: return search.source
    case .songlist: return songList.source
    case .top: return leaderboard.source
    default: return ""
    }
  }

  private func platformName(_ id: String) -> String {
    let type = settings.string("common.sourceNameType")
    return i18n.t("source_\(type)_\(id)")
  }

  private func selectPlatform(_ id: String) async {
    switch selectedTab {
    case .search: await search.selectSource(id)
    case .songlist: await songList.selectSource(id)
    case .top: await leaderboard.selectSource(id)
    default: break
    }
  }

  private var platformSelector: some View {
    Menu {
      ForEach(platformSourceIDs, id: \.self) { id in
        Button {
          Task { await selectPlatform(id) }
        } label: {
          if id == platformCurrentID {
            Label(platformName(id), systemImage: "checkmark")
          } else {
            Text(platformName(id))
          }
        }
      }
    } label: {
      HStack(spacing: 4) {
        Text(platformName(platformCurrentID))
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-font"))
          .lineLimit(1)
          .minimumScaleFactor(0.7)
          .frame(maxWidth: .infinity, alignment: .leading)
        Image(systemName: "chevron.down")
          .font(.system(size: 11, weight: .semibold))
          .foregroundColor(themeManager.color("c-font-label"))
      }
      .padding(.horizontal, 6)
      .frame(width: 84, height: 32)
      .background(themeManager.color("c-content-background"))
      .clipShape(Capsule())
      .overlay(
        Capsule().stroke(themeManager.color("c-border-background"), lineWidth: 1)
      )
      .contentShape(Rectangle())
    }
  }

  private var topBar: some View {
    HStack(spacing: 12) {
      HStack(spacing: 4) {
        if let onBack = detailChrome.onBack {
          Button {
            onBack()
          } label: {
            Image(systemName: "chevron.left")
              .font(.system(size: 18, weight: .semibold))
              .foregroundColor(themeManager.color("c-font"))
              .frame(width: 32, height: 36)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        } else if selectedTab == .search || selectedTab == .songlist || selectedTab == .top {
          platformSelector
        } else {
          Color.clear.frame(width: 32, height: 36)
        }
      }
      .frame(width: 84, alignment: .leading)

      Text(detailChrome.title ?? i18n.t(selectedTab.titleKey))
        .font(.system(size: 18, weight: .bold))
        .foregroundColor(themeManager.color("c-font"))
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .lineLimit(1)
        .allowsHitTesting(false)

      HStack(spacing: 0) {
        Color.clear.frame(width: 48, height: 36)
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
      }
      .frame(width: 84, alignment: .trailing)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
    .background(themeManager.color("c-content-background"))
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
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

#Preview {
  let container = PreviewContainer.make()
  return DrawerTabShell(
    container: container,
    onOpenPlayer: {},
    onOpenQueue: {},
    onAbout: {},
    onJumpList: {}
  )
  .previewEnvironment(container)
}
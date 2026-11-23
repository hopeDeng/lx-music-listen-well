import SwiftUI

/// 我的列表页，复刻 Android `screens/Home/Views/Mylist`：
/// - 顶栏 ActiveList：当前列表名（点击开列表抽屉）+ 搜索按钮（对照 MusicList/ActiveList.tsx:61）
/// - 主体复用 OnlineListView 显示 activeList 歌曲（多选/歌曲菜单沿用组件能力）
/// - 列表导航抽屉 MyListDrawer：宽 82% 上限 400（对照 Mylist/index.tsx:55），
///   点击切 activeList 并关抽屉；@AppStorage 持久化上次选中列表
/// - 列表内搜索 ListMusicSearchOverlay：200ms 防抖，点击结果定位/播放
/// - ⋮ 管理菜单 ListManageMenu（新建/重命名/排序/去重/导入导出/删除）
/// temp 列表显示 playback.queue（当前播放队列）。
struct MineView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  @AppStorage(Self.activeListKey) private var activeListID = "default"
  @State private var isDrawerOpen = false
  @State private var isSearching = false
  @State private var isMultiSelect = false
  @State private var managedList: ManagedList?
  @State private var jumpTarget: Int?
  /// 来自 PlayerBar 长按的定位请求（token 递增触发）
  var jumpRequest: Int = 0

  static let activeListKey = "mylist.activeListId"

  init(container: AppContainer, playback: PlaybackController, jumpRequest: Int = 0) {
    self.container = container
    self.playback = playback
    self.jumpRequest = jumpRequest
  }

  /// 管理菜单目标（String 包装为 Identifiable 供 sheet(item:)）
  private struct ManagedList: Identifiable {
    let id: String
  }

  private var activeSongs: [MusicInfo] {
    activeListID == UserLibraryStore.tempID
      ? playback.queue
      : (library.playlist(id: activeListID)?.songs ?? [])
  }

  private var onlineSongs: [OnlineSong] {
    activeSongs.map(OnlineSong.init(musicInfo:))
  }

  private var activeListName: String {
    switch activeListID {
    case UserLibraryStore.defaultID: return i18n.t("list_name_default")
    case UserLibraryStore.loveID: return i18n.t("list_name_love")
    case UserLibraryStore.tempID: return i18n.t("list_name_temp")
    default: return library.playlist(id: activeListID)?.name ?? i18n.t("list_name_default")
    }
  }

  var body: some View {
    ZStack(alignment: .leading) {
      VStack(spacing: 0) {
        activeListBar
        OnlineListView(
          songs: onlineSongs,
          status: .end,
          isMultiSelect: $isMultiSelect,
          playback: playback,
          listID: activeListID,
          jumpToIndex: jumpTarget
        )
      }
      .background(themeManager.color("c-app-background").ignoresSafeArea())

      if isSearching {
        ListMusicSearchOverlay(
          songs: activeSongs,
          onSelect: { song in
            isSearching = false
            play(song)
          },
          onDismiss: { isSearching = false }
        )
        .transition(.opacity)
      }

      if isDrawerOpen {
        Color.black.opacity(0.35)
          .ignoresSafeArea()
          .onTapGesture { setDrawer(open: false) }
          .transition(.opacity)

        MyListDrawer(
          activeListID: activeListID,
          playback: playback,
          onSelect: { id in selectList(id) },
          onManage: { id in managedList = ManagedList(id: id) }
        )
        .frame(width: min(400, UIScreen.main.bounds.width * 0.82))
        .frame(maxHeight: .infinity)
        .transition(.move(edge: .leading))
      }
    }
    .animation(.easeInOut(duration: 0.25), value: isDrawerOpen)
    .animation(.easeInOut(duration: 0.2), value: isSearching)
    .sheet(item: $managedList) { item in
      ListManageMenu(listID: item.id, playback: playback) {
        if activeListID == item.id {
          activeListID = UserLibraryStore.defaultID
        }
      }
    }
    .onAppear { validateActiveList() }
    .onChange(of: library.playlists) { _ in validateActiveList() }
    .onChange(of: jumpRequest) { _ in
      guard let listID = playback.currentListID, listID != UserLibraryStore.tempID else { return }
      if listID != activeListID { activeListID = listID }
      if activeListID == listID {
        Task {
          try? await Task.sleep(nanoseconds: 200_000_000)
          jumpTarget = playback.currentIndex
        }
      }
    }
  }

  // MARK: - 顶栏（对照 MusicList/ActiveList：高 36 + 底部分隔线）

  private var activeListBar: some View {
    HStack(spacing: 0) {
      Button {
        setDrawer(open: true)
      } label: {
        HStack(spacing: 10) {
          Image(systemName: "chevron.right")
            .font(.system(size: 12, weight: .semibold))
          Text(activeListName)
            .font(.system(size: 15))
            .lineLimit(1)
          Spacer(minLength: 0)
        }
        .padding(.leading, 15)
        .foregroundColor(themeManager.color("c-font"))
        .frame(height: 36)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      Button {
        isSearching = true
      } label: {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 16))
          .foregroundColor(themeManager.color("c-font"))
          .frame(width: 46, height: 36)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  // MARK: - 交互

  private func setDrawer(open: Bool) {
    withAnimation(.easeInOut(duration: 0.25)) {
      isDrawerOpen = open
    }
  }

  private func selectList(_ id: String) {
    activeListID = id
    isMultiSelect = false
    setDrawer(open: false)
  }

  /// 搜索结果点击：关闭浮层并按当前列表队列定位播放
  private func play(_ song: MusicInfo) {
    guard let index = activeSongs.firstIndex(where: {
      $0.id == song.id && $0.source == song.source
    }) else { return }
    playback.play(queue: activeSongs, startingAt: index, listID: activeListID)
  }

  /// 持久化的 activeList 可能已被删除/不存在，回退 default
  private func validateActiveList() {
    if activeListID == UserLibraryStore.tempID
      || activeListID == UserLibraryStore.defaultID
      || activeListID == UserLibraryStore.loveID {
      return
    }
    if library.playlist(id: activeListID) == nil {
      activeListID = UserLibraryStore.defaultID
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return MineView(container: container, playback: container.playback)
    .previewEnvironment(container)
}
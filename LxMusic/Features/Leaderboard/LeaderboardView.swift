import SwiftUI

/// 排行榜，复刻 Android `screens/Home/Views/Leaderboard/Vertical`（index/HeaderBar/MusicList）：
/// - 顶栏高 38 横排：音源下拉 SourceSelector + 当前榜单名按钮（点击开榜单抽屉），
///   底部 1pt 分隔线（c-border-background）。
/// - 默认 source=kw、boardId=kw__16（热歌榜），持久化 `@leaderboard_setting`；
///   切音源自动选该源首榜。
/// - 榜单抽屉：侧滑（宽 82% 上限 200，左/右跟随 common.drawerLayoutPosition），
///   BoardsDrawer 纯文字行，单击切榜（重载歌曲 + 保存设置 + 关抽屉），
///   长按 Menu「播放」「收藏」（收藏建本地列表记 sourceListId=board__{id}）。
/// - 歌曲列表：复用 OnlineListView（boardSongs 分页/多选/菜单）。
/// 注：原 BoardDetailView（NetEase 风格 push 详情）已删除，抽屉内切榜即可；
///   BoardDetailViewModel 保留（LeaderboardViewModelTests 仍覆盖其分页逻辑）。
struct LeaderboardView: View {
  @ObservedObject var viewModel: LeaderboardViewModel
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings

  @State private var isDrawerOpen = false
  @State private var isMultiSelect = false
  @State private var isCollecting = false
  @State private var duplicateBoard: OnlineBoard?
  @State private var duplicateTarget: UserPlaylist?
  @State private var showDuplicateAlert = false
  @State private var toastText: String?

  private var drawerEdge: Edge {
    settings.string("common.drawerLayoutPosition") == "right" ? .trailing : .leading
  }

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: drawerEdge == .leading ? .leading : .trailing) {
        VStack(spacing: 0) {
          headerBar
          OnlineListView(
            songs: viewModel.songs,
            status: viewModel.listStatus,
            isMultiSelect: $isMultiSelect,
            playback: playback,
            onLoadMore: { Task { await viewModel.loadMore() } },
            onRefresh: { Task { await viewModel.refresh() } }
          )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        if isDrawerOpen {
          Color.black.opacity(0.35)
            .ignoresSafeArea()
            .onTapGesture { setDrawer(open: false) }
            .transition(.opacity)

          BoardsDrawer(
            boards: viewModel.boards,
            activeId: viewModel.boardId,
            onSelect: { board in
              setDrawer(open: false)
              Task { await viewModel.selectBoard(board) }
            },
            onPlay: { board in
              setDrawer(open: false)
              playBoard(board)
            },
            onCollect: { board in
              setDrawer(open: false)
              collectBoard(board)
            }
          )
          .frame(width: min(geometry.size.width * 0.82, 200))
          .frame(maxHeight: .infinity)
          .background(themeManager.color("c-content-background"))
          .transition(.move(edge: drawerEdge))
        }
      }
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .navigationBarHidden(true)
    .task {
      await viewModel.activate()
    }
    .alert(
      i18n.t("duplicate_list_tip", ["name": duplicateTarget?.name ?? ""]),
      isPresented: $showDuplicateAlert,
      presenting: duplicateTarget
    ) { target in
      Button(i18n.t("confirm_button_text")) {
        if let board = duplicateBoard {
          performCollect(board, replacing: target)
        }
      }
      Button(i18n.t("list_import_part_button_cancel"), role: .cancel) {}
    }
    .overlay(alignment: .top) { toastView }
  }

  // MARK: - 顶栏（对照 HeaderBar：高 38 横排 SourceSelector + ActiveListName，底部分隔线）

  private var headerBar: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        sourceSelector
        boardNameButton
      }
      .frame(height: 38)

      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  /// 音源下拉（对照 SourceSelector：文字按钮 + Menu，源名受 common.sourceNameType）
  private var sourceSelector: some View {
    Menu {
      ForEach(LeaderboardViewModel.sources, id: \.self) { id in
        Button {
          Task { await viewModel.selectSource(id) }
        } label: {
          if id == viewModel.source {
            Label(sourceName(id), systemImage: "checkmark")
          } else {
            Text(sourceName(id))
          }
        }
      }
    } label: {
      Text(sourceName(viewModel.source))
        .font(.system(size: 15))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(1)
        .padding(.horizontal, 12)
        .frame(height: 38)
        .contentShape(Rectangle())
    }
    .fixedSize(horizontal: true, vertical: false)
  }

  /// 当前榜单名按钮（对照 ActiveListName：flex 1 文字，点击开抽屉）
  private var boardNameButton: some View {
    Button {
      setDrawer(open: true)
    } label: {
      Text(viewModel.activeBoardName)
        .font(.system(size: 15))
        .foregroundColor(themeManager.color("c-button-font"))
        .lineLimit(1)
        .padding(.leading, 10)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 38)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  // MARK: - 抽屉长按菜单行为（对照 listAction.ts handlePlay/handleCollect）

  /// 播放榜单：play(queue:)（temp-list+后台全量优化记 Backlog S5）
  private func playBoard(_ board: OnlineBoard) {
    Task {
      do {
        let songs = try await viewModel.songsForPlay(board)
        guard !songs.isEmpty else { return }
        playback.play(
          queue: songs.map(MusicInfo.init(onlineSong:)),
          startingAt: 0
        )
      } catch {
        showToast(error.localizedDescription)
      }
    }
  }

  /// 收藏榜单：已有同 sourceListId=board__{id} 列表→确认更新；否则拉全量新建
  private func collectBoard(_ board: OnlineBoard) {
    guard !isCollecting else { return }
    let listId = "board__\(LeaderboardViewModel.androidId(board))"
    if let existing = library.playlists.first(where: { $0.sourceListId == listId }) {
      duplicateBoard = board
      duplicateTarget = existing
      showDuplicateAlert = true
    } else {
      performCollect(board, replacing: nil)
    }
  }

  private func performCollect(_ board: OnlineBoard, replacing existing: UserPlaylist?) {
    guard !isCollecting else { return }
    isCollecting = true
    Task {
      defer { isCollecting = false }
      do {
        let all = try await viewModel.loadAllSongs(for: board)
        let infos = all.map(MusicInfo.init(onlineSong:))
        if let existing {
          library.replaceSongs(in: existing.id, with: infos)
        } else {
          let playlist = library.createPlaylist(
            name: board.name,
            source: board.source,
            sourceListId: "board__\(LeaderboardViewModel.androidId(board))"
          )
          for info in infos {
            library.add(info, to: playlist.id)
          }
        }
        showToast(i18n.t("collect_success"))
      } catch {
        showToast(error.localizedDescription)
      }
    }
  }

  // MARK: - Helpers

  private func setDrawer(open: Bool) {
    withAnimation(.easeInOut(duration: 0.25)) {
      isDrawerOpen = open
    }
  }

  /// 源名受 common.sourceNameType（alias 别名 / real 原名），对照 useSourceListI18n
  private func sourceName(_ id: String) -> String {
    let type = settings.string("common.sourceNameType")
    return i18n.t("source_\(type)_\(id)")
  }

  // MARK: - Toast

  @ViewBuilder
  private var toastView: some View {
    if let toastText {
      Text(toastText)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundColor(themeManager.color("c-font"))
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(themeManager.color("c-content-background").opacity(0.96))
        .clipShape(Capsule())
        .overlay(
          Capsule().stroke(themeManager.color("c-border-background"), lineWidth: 1)
        )
        .padding(.top, 58)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
  }

  private func showToast(_ message: String) {
    withAnimation(.easeInOut(duration: 0.2)) { toastText = message }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
      withAnimation(.easeInOut(duration: 0.2)) { toastText = nil }
    }
  }
}

// MARK: - Preview

#Preview {
  let container = PreviewContainer.make()
  let defaults = UserDefaults(suiteName: "preview.leaderboard") ?? .standard
  let viewModel = LeaderboardViewModel(service: PreviewFakeBoardService(), defaults: defaults)
  return LeaderboardView(viewModel: viewModel, playback: container.playback)
    .previewEnvironment(container)
}
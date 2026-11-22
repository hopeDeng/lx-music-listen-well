import SwiftUI

/// 歌单详情，复刻 Android `screens/SonglistDetail`（Header + ActionBar + MusicList/listAction）：
/// - 固定头部（不随列表滚动）：顶部 44pt 返回导航栏（左侧系统 chevron.left + 居中歌单名），
///   下方信息区（对照 ListHeaderComponent）：
///   70×70 封面圆角 4 + 播放量底部黑色半透明条白字 12 覆盖；
///   右侧歌单名 14 号 1 行 + 简介 13 号灰色最多 3 行（不显示作者）。
///   数据优先传入 listInfo，详情接口回填 desc/playCount/img。
/// - ActionBar：头部下方两等宽文字按钮「收藏歌单/播放全部」（返回在顶部导航栏左侧）
///   （上下 padding 12 字号 13；详情未加载完成前两个点击无效）。
/// - 播放全部：直接播已加载列表（Android setTempList+后台拉全量优化记 Backlog S5）。
/// - 收藏：已有同 source+sourceListId 列表→确认弹窗后整单更新；
///   否则拉全量 createPlaylist+逐首 add 并记 source/sourceListId，toast 收藏成功
///   （listUpdateInfo 自动更新跟踪记 Backlog）。
/// - 歌曲列表：复用 OnlineListView（分页/多选/菜单）。
struct SongListDetailView: View {
  @ObservedObject var playback: PlaybackController
  @StateObject private var viewModel: SongListDetailViewModel
  private let title: String
  private let cover: String?
  private let listInfo: OnlineSongList?

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  @State private var isMultiSelect = false
  @State private var isCollecting = false
  @State private var duplicateTarget: UserPlaylist?
  @State private var showDuplicateAlert = false
  @State private var toastText: String?

  init(
    service: OnlineSongListProviding,
    source: String,
    id: String,
    title: String,
    cover: String? = nil,
    listInfo: OnlineSongList? = nil,
    playback: PlaybackController
  ) {
    self.title = title
    self.cover = cover
    self.listInfo = listInfo
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: SongListDetailViewModel(service: service, source: source, id: id)
    )
  }

  var body: some View {
    VStack(spacing: 0) {
      detailNavBar
      fixedHeader
      OnlineListView(
        songs: viewModel.songs,
        status: viewModel.listStatus,
        isMultiSelect: $isMultiSelect,
        playback: playback,
        onLoadMore: {
          Task {
            if viewModel.songs.isEmpty {
              await viewModel.load()
            } else {
              await viewModel.loadMore()
            }
          }
        },
        onRefresh: { Task { await viewModel.refresh() } },
        showsBuiltInHeader: false
      )
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .navigationBarHidden(true)
    .task {
      if viewModel.songs.isEmpty { await viewModel.load() }
    }
    .alert(
      i18n.t("duplicate_list_tip", ["name": duplicateTarget?.name ?? ""]),
      isPresented: $showDuplicateAlert,
      presenting: duplicateTarget
    ) { target in
      Button(i18n.t("confirm_button_text")) {
        performCollect(replacing: target)
      }
      Button(i18n.t("list_import_part_button_cancel"), role: .cancel) {}
    }
    .overlay(alignment: .top) { toastView }
  }

  // MARK: - 顶部返回导航栏（固定，左侧系统返回 + 严格居中标题）

  private var detailNavBar: some View {
    ZStack {
      HStack(spacing: 0) {
        Button { dismiss() } label: {
          Image(systemName: "chevron.left")
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(themeManager.color("c-font"))
            .frame(width: 38, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        Spacer()
      }
      Text(displayName)
        .font(.system(size: 17, weight: .semibold))
        .foregroundColor(themeManager.color("c-font"))
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 44)
        .allowsHitTesting(false)
    }
    .frame(height: 44)
    .background(themeManager.color("c-content-background"))
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  // MARK: - 固定信息头部（对照 Header.tsx：padding 10 横排 封面 + 名字/简介，下接 ActionBar）

  private var fixedHeader: some View {
    VStack(spacing: 0) {
      HStack(alignment: .top, spacing: 5) {
        coverView
        VStack(alignment: .leading, spacing: 4) {
          Text(displayName)
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font"))
            .lineLimit(1)
          if !displayDescFlat.isEmpty {
            Text(displayDescFlat)
              .font(.system(size: 13))
              .foregroundColor(themeManager.color("c-font-label"))
              .lineLimit(3)
              .multilineTextAlignment(.leading)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(10)

      actionBar

      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
    .background(themeManager.color("c-content-background"))
  }

  /// 70×70 封面圆角 4，播放量以底部黑色半透明条白字 12 覆盖（对照 Pic + playCount 样式）
  private var coverView: some View {
    CoverArt(url: displayCover, seed: viewModel.id, radius: 4)
      .frame(width: 70, height: 70)
      .overlay(alignment: .bottom) {
        if let playCount = displayPlayCount, !playCount.isEmpty {
          Text(playCount)
            .font(.system(size: 12))
            .foregroundColor(.white)
            .lineLimit(1)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.5))
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
  }

  // MARK: - ActionBar（对照 ActionBar.tsx：两等宽 50%，上下 padding 12，字号 13）

  private var actionBar: some View {
    HStack(spacing: 0) {
      actionButton(title: i18n.t("collect_songlist"), action: collect)
      actionButton(title: i18n.t("play_all"), action: playAll)
    }
  }

  private func actionButton(title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 13))
        .foregroundColor(themeManager.color("c-button-font"))
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  // MARK: - 显示数据（优先传入 listInfo，详情接口回填 desc/playCount/img）

  private var displayName: String {
    if let name = listInfo?.name, !name.isEmpty { return name }
    if let name = viewModel.info?.name, !name.isEmpty { return name }
    return title
  }

  private var displayDescFlat: String {
    (viewModel.info?.desc ?? "").replacingOccurrences(of: "\n", with: " ")
  }

  private var displayPlayCount: String? {
    listInfo?.playCount ?? viewModel.info?.playCount
  }

  private var displayCover: String? {
    listInfo?.img ?? viewModel.info?.img ?? cover
  }

  // MARK: - 行为（对照 listAction.ts）

  /// 播放全部：S3 直接播已加载列表（temp-list+后台全量优化记 Backlog S5）
  private func playAll() {
    guard viewModel.hasDetail, !viewModel.songs.isEmpty else { return }
    playback.play(
      queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
      startingAt: 0
    )
  }

  /// 收藏歌单：已有同 source+sourceListId 列表→确认更新；否则拉全量新建
  private func collect() {
    guard viewModel.hasDetail, !isCollecting else { return }
    if let existing = library.playlists.first(where: {
      $0.source == viewModel.source && $0.sourceListId == viewModel.id
    }) {
      duplicateTarget = existing
      showDuplicateAlert = true
    } else {
      performCollect(replacing: nil)
    }
  }

  private func performCollect(replacing existing: UserPlaylist?) {
    guard !isCollecting else { return }
    isCollecting = true
    Task {
      defer { isCollecting = false }
      do {
        let all = try await viewModel.loadAllSongs()
        let infos = all.map(MusicInfo.init(onlineSong:))
        if let existing {
          library.replaceSongs(in: existing.id, with: infos)
        } else {
          let playlist = library.createPlaylist(
            name: displayName,
            source: viewModel.source,
            sourceListId: viewModel.id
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
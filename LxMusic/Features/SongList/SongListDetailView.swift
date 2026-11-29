import SwiftUI

/// 歌单详情，复刻 Android `screens/SonglistDetail`（Header + ActionBar + MusicList/listAction）：
/// - 固定头部（不随列表滚动）：顶部 44pt 返回导航栏（左侧 chevron.left + 居中歌单名），
///   下方信息区（对照 ListHeaderComponent）：
///   70×70 封面圆角 4 + 播放量底部黑色半透明条白字 12 覆盖；
///   右侧简介 13 号灰色最多 3 行（不显示标题/作者），下方「收藏歌单/播放全部」胶囊按钮。
///   数据优先传入 listInfo，详情接口回填 desc/playCount/img。
/// - 操作按钮：并入封面右侧头部（详情未加载完成前不可操作）。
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
  @EnvironmentObject private var detailChrome: DetailChromeState
  @Environment(\.dismiss) private var dismiss

  @State private var chromeID: UUID?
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
      fixedHeader
      OnlineListView(
        songs: viewModel.songs,
        status: viewModel.listStatus,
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
    .onAppear {
      chromeID = detailChrome.push(title: displayName, onBack: { dismiss() })
    }
    .onDisappear {
      if let chromeID { detailChrome.remove(id: chromeID) }
      chromeID = nil
    }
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

  // MARK: - 固定信息头部

  private var fixedHeader: some View {
    VStack(spacing: 0) {
      HStack(alignment: .top, spacing: 8) {
        coverView
        VStack(alignment: .leading, spacing: 4) {
          Text(displayDescFlat)
            .font(.system(size: 13))
            .foregroundColor(themeManager.color("c-font-label"))
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)

          Spacer(minLength: 0)

          HStack(spacing: 8) {
            collectButton
            Spacer(minLength: 8)
            playAllButton
          }
          .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 76)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)

      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
    .background(themeManager.color("c-content-background"))
  }

  /// 76×76 封面圆角 4，播放量以底部黑色半透明条白字 12 覆盖（对照 Pic + playCount 样式）
  private var coverView: some View {
    CoverArt(url: displayCover, seed: viewModel.id, radius: 4)
      .frame(width: 76, height: 76)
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

  // MARK: - 胶囊按钮（复用 DetailHeaderView 视觉语言）

  private var collectButton: some View {
    Button(action: collect) {
      HStack(spacing: 4) {
        Image(systemName: "heart")
          .font(.system(size: 10, weight: .bold))
        Text(i18n.t("collect_songlist"))
          .font(.system(size: 12, weight: .semibold))
          .lineLimit(1)
      }
      .foregroundColor(themeManager.color("c-font"))
      .padding(.horizontal, 10)
      .frame(height: 32)
      .background(themeManager.color("c-content-background"))
      .clipShape(Capsule())
      .overlay(
        Capsule().stroke(themeManager.color("c-border-background"), lineWidth: 1)
      )
    }
    .buttonStyle(.plain)
    .disabled(!viewModel.hasDetail || isCollecting)
    .opacity(viewModel.hasDetail && !isCollecting ? 1 : 0.5)
  }

  private var playAllButton: some View {
    Button(action: playAll) {
      HStack(spacing: 4) {
        Image(systemName: "play.fill")
          .font(.system(size: 10, weight: .bold))
        Text(i18n.t("play_all"))
          .font(.system(size: 12, weight: .semibold))
          .lineLimit(1)
      }
      .foregroundColor(.white)
      .padding(.horizontal, 10)
      .frame(height: 32)
      .background(LxTheme.gradient)
      .clipShape(Capsule())
    }
    .buttonStyle(.plain)
    .disabled(viewModel.songs.isEmpty)
    .opacity(viewModel.songs.isEmpty ? 0.5 : 1)
  }

  // MARK: - 显示数据（优先传入 listInfo，详情接口回填 desc/playCount/img）

  private var displayName: String {
    if let name = listInfo?.name, !name.isEmpty { return name }
    if let name = viewModel.info?.name, !name.isEmpty { return name }
    return title
  }

  private var displayDescFlat: String {
    let text = (viewModel.info?.desc ?? "").replacingOccurrences(of: "\n", with: " ")
    return text.isEmpty ? i18n.t("list_desc_fallback") : text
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

#Preview {
  let container = PreviewContainer.make()
  return SongListDetailView(
    service: PreviewFakeSongListService(),
    source: "wy",
    id: "l1",
    title: "华语经典",
    playback: container.playback
  )
  .previewEnvironment(container)
  .environmentObject(DetailChromeState())
}

import SwiftUI

/// 分页加载状态，对照 Android `OnlineList/List.tsx` 的 Status。
enum OnlineListLoadStatus: Equatable {
  case idle, loading, end, error
}

/// 通用在线歌曲列表，复刻 Android `components/OnlineList`（List + ListItem + MultipleModeBar + ListMenu）。
/// S3 搜索 / S4 歌单详情复用：输入 songs + 加载状态 + 播放控制器 + isMultiSelect 绑定与加载回调。
/// - 点击行：多选→model.tap；否则按 `list.isClickPlayList` 决定 play(queue:startingAt:) 或 playSingle。
/// - 长按行：选中并进入多选。
/// - ⋮：弹 SongMenuSheet（多选且有选中→批量稍后播放/批量添加到）。
/// - 滚动到底自动 onLoadMore；footer 加载中/到底啦/失败点击重试。
struct OnlineListView: View {
  let songs: [OnlineSong]
  var status: OnlineListLoadStatus = .idle
  /// 音源徽章开关覆盖（聚合 all 源时传 true）；nil → 设置 `list.isShowSource`
  var showSource: Bool? = nil
  @Binding var isMultiSelect: Bool
  @ObservedObject var playback: PlaybackController
  /// 我的列表上下文列表 id（nil = 在线搜索/歌单详情，⋮ 菜单走在线版）
  var listID: String? = nil
  /// 外部请求跳转到指定 index（一次性 token 变化时触发）
  var jumpToIndex: Int? = nil
  var onLoadMore: () -> Void = {}
  var onRefresh: (() -> Void)? = nil
  /// 随列表滚动的头部（对照 Android OnlineList 的 ListHeaderComponent，歌单详情用）
  var header: AnyView? = nil
  /// 是否渲染随列表滚动的头部（歌单详情固定头部时传 false）
  var showsBuiltInHeader: Bool = true

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings

  @State private var model = MultiSelectModel()
  @State private var menuSong: OnlineSong?

  private var effectiveShowSource: Bool {
    showSource ?? settings.bool("list.isShowSource")
  }

  private var selectedSongs: [OnlineSong] {
    guard isMultiSelect else { return [] }
    return model.selected.sorted().compactMap { songs.indices.contains($0) ? songs[$0] : nil }
  }

  var body: some View {
    ZStack(alignment: .bottom) {
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing: 0) {
            if showsBuiltInHeader, let header {
              header
            }
            // 用 offset 作 id：我的列表允许重复歌曲（去重前同 id 共存），element.id 会冲突
            ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
              OnlineSongRow(
                song: song,
                index: index,
                showSource: effectiveShowSource,
                isSelected: isMultiSelect && model.selected.contains(index),
                onTap: { handleTap(index) },
                onLongPress: { handleLongPress(index) },
                onMenu: { menuSong = song }
              )
              .onAppear {
                if index == songs.count - 1 { triggerLoadMore() }
              }
            }
            footer
              .padding(.bottom, isMultiSelect ? 40 : 0)
          }
        }
        .modifier(OptionalRefresh(onRefresh: onRefresh))
        .onChange(of: jumpToIndex) { target in
          guard let target, songs.indices.contains(target) else { return }
          withAnimation { proxy.scrollTo(target, anchor: .center) }
        }
      }

      if isMultiSelect {
        MultipleModeBar(model: $model, count: songs.count) {
          exitMultiSelect()
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
    .animation(.easeInOut(duration: 0.2), value: isMultiSelect)
    .sheet(item: $menuSong) { song in
      SongMenuSheet(
        song: song,
        selectedSongs: selectedSongs,
        playback: playback,
        listID: listID,
        onFinished: { exitMultiSelect() }
      )
    }
    .onChange(of: songs) { newValue in
      // 列表替换后清理越界选中（对照 Android setList 非 append 时清空选择）
      if model.selected.contains(where: { $0 >= newValue.count }) {
        model.reset()
        if isMultiSelect { exitMultiSelect() }
      }
    }
  }

  // MARK: - Footer（对照 Android List.tsx Footer）

  @ViewBuilder
  private var footer: some View {
    switch status {
    case .idle:
      EmptyView()
    case .loading:
      HStack(spacing: 6) {
        ProgressView()
        Text(i18n.t("list_loading"))
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
      }
      .frame(maxWidth: .infinity)
      .padding(10)
    case .end:
      Text(i18n.t("list_end"))
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font-label"))
        .frame(maxWidth: .infinity)
        .padding(10)
    case .error:
      Button {
        onLoadMore()
      } label: {
        Text(i18n.t("list_error"))
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(maxWidth: .infinity)
          .padding(10)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
  }

  // MARK: - 交互

  private func triggerLoadMore() {
    guard status == .idle, !songs.isEmpty else { return }
    onLoadMore()
  }

  private func handleTap(_ index: Int) {
    guard songs.indices.contains(index) else { return }
    if isMultiSelect {
      model.tap(index)
      return
    }
    let info = MusicInfo(onlineSong: songs[index])
    if settings.bool("list.isClickPlayList") {
      playback.play(
        queue: songs.map(MusicInfo.init(onlineSong:)),
        startingAt: index,
        listID: listID
      )
    } else {
      playback.playSingle(info)
    }
  }

  private func handleLongPress(_ index: Int) {
    guard !isMultiSelect, songs.indices.contains(index) else { return }
    model.reset()
    model.tap(index)
    withAnimation(.easeInOut(duration: 0.2)) {
      isMultiSelect = true
    }
  }

  private func exitMultiSelect() {
    model.reset()
    withAnimation(.easeInOut(duration: 0.2)) {
      isMultiSelect = false
    }
  }
}

/// 可选下拉刷新：未提供 onRefresh 时不启用 refreshable。
private struct OptionalRefresh: ViewModifier {
  let onRefresh: (() -> Void)?

  func body(content: Content) -> some View {
    if let onRefresh {
      content.refreshable { onRefresh() }
    } else {
      content
    }
  }
}

// MARK: - Previews

#Preview {
  let container = PreviewContainer.make()
  return OnlineListView(
    songs: [
      previewSong("s1", "晴天", "周杰伦"),
      previewSong("s2", "稻香", "周杰伦"),
    ],
    isMultiSelect: .constant(false),
    playback: container.playback
  )
  .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  return Text("预览").modifier(OptionalRefresh(onRefresh: {}))
    .previewEnvironment(container)
}
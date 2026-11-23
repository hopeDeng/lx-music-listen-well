import SwiftUI

/// 歌单卡片网格，复刻 Android `SongList/components/Songlist`（List + ListItem）：
/// - 自适应列数：n = width / (MIN_WIDTH 110 + GAP 20)，上限 10，最少 2 列，
///   itemWidth = (width - 20) / num（对照 List.tsx rowInfo）
/// - 列表左右 padding 10，卡片 margin 10：正方形封面圆角 4 + 阴影 + 下方 2 行名字 12 号
///   （不显示播放量/作者）
/// - 末尾补空白占位对齐；onEndReached 加载下一页；footer loading/end/error 三态
///   （error 可点重试）；下拉刷新 page=1
struct SongListCardGrid: View {
  let lists: [OnlineSongList]
  let status: OnlineListLoadStatus
  let service: OnlineSongListProviding
  @ObservedObject var playback: PlaybackController
  var onLoadMore: () -> Void = {}
  var onRefresh: () async -> Void = {}

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  private let minWidth: CGFloat = 110
  private let gap: CGFloat = 20

  var body: some View {
    GeometryReader { geometry in
      let row = rowInfo(width: geometry.size.width)
      ScrollView(showsIndicators: false) {
        LazyVGrid(
          columns: Array(
            repeating: GridItem(.fixed(row.itemWidth), spacing: 0, alignment: .top),
            count: row.num
          ),
          alignment: .leading,
          spacing: 0
        ) {
          ForEach(Array(lists.enumerated()), id: \.offset) { index, list in
            card(list)
              .frame(width: row.itemWidth)
              .onAppear {
                if index == lists.count - 1 { onLoadMore() }
              }
          }
          // 末尾空白占位（对照 List.tsx whiteItemNum，保持末行对齐）
          ForEach(0..<blankCount(num: row.num), id: \.self) { _ in
            Color.clear
              .frame(width: row.itemWidth, height: 1)
          }
        }
        .padding(.horizontal, 10)

        footer
      }
      .refreshable { await onRefresh() }
    }
  }

  // MARK: - 列宽计算（对照 List.tsx:114 rowInfo）

  private func rowInfo(width: CGFloat) -> (num: Int, itemWidth: CGFloat) {
    guard width > gap else { return (2, max((width - gap) / 2, 0)) }
    var n = width / (minWidth + gap)
    if n > 10 { n = 10 }
    let computedItemWidth = floor((width - gap) / n)
    guard computedItemWidth > 0 else { return (2, (width - gap) / 2) }
    let num = max(Int(floor(width / computedItemWidth)), 2)
    return (num, (width - gap) / CGFloat(num))
  }

  private func blankCount(num: Int) -> Int {
    guard num > 0, !lists.isEmpty else { return 0 }
    return (num - lists.count % num) % num
  }

  // MARK: - 卡片（对照 ListItem：margin 10 + 正方形封面圆角 4 阴影 + 名字 12 号 2 行）

  private func card(_ list: OnlineSongList) -> some View {
    NavigationLink {
      SongListDetailView(
        service: service,
        source: list.source,
        id: list.id,
        title: list.name,
        cover: list.img,
        listInfo: list,
        playback: playback
      )
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        CoverArt(url: list.img, seed: list.id, radius: 4)
          .shadow(color: Color.black.opacity(0.2), radius: 1.41, x: 0, y: 1)
        Text(list.name)
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font"))
          .lineLimit(2)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(10)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  // MARK: - Footer（对照 Footer：居中文字 padding 10，error 可点重试）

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
      Button(action: onLoadMore) {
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
}

#Preview {
  let container = PreviewContainer.make()
  return SongListCardGrid(
    lists: [
      previewList("l1", "华语经典"),
      previewList("l2", "深夜单曲"),
      previewList("l3", "周末推荐"),
    ],
    status: .end,
    service: PreviewFakeSongListService(),
    playback: container.playback
  )
  .previewEnvironment(container)
}

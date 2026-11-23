import SwiftUI

/// 榜单抽屉内容，复刻 Android `Leaderboard/BoardsList`（List + ListItem + ListMenu）：
/// 纯文字行（字号 14，上下 padding 10，左 5 右 10），
/// 选中项左侧 chevron-right 小图标（12 号）+ 高亮文字；
/// 单击切榜（父视图重载歌曲 + 保存设置 + 关抽屉），
/// 长按弹 Menu「播放」「收藏」（对照 ListMenu：play/collect）。
struct BoardsDrawer: View {
  let boards: [OnlineBoard]
  let activeId: String
  var onSelect: (OnlineBoard) -> Void
  var onPlay: (OnlineBoard) -> Void
  var onCollect: (OnlineBoard) -> Void

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  var body: some View {
    ScrollView(showsIndicators: false) {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(boards) { board in
          row(board)
        }

        // 榜单未加载完成时显示加载中（对照 BoardsList blankView list_loading）
        if boards.isEmpty {
          Text(i18n.t("list_loading"))
            .font(.system(size: 13))
            .foregroundColor(themeManager.color("c-font-label"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
        }
      }
    }
  }

  // MARK: - 行（对照 ListItem.tsx：padding 左5/右10/上下10，选中 chevron-right + 高亮）

  private func row(_ board: OnlineBoard) -> some View {
    let active = LeaderboardViewModel.androidId(board) == activeId
    return Button {
      onSelect(board)
    } label: {
      HStack(spacing: 0) {
        if active {
          Image(systemName: "chevron.right")
            .font(.system(size: 12))
            .foregroundColor(themeManager.color("c-primary-font"))
            .padding(.leading, 3)
        }
        Text(board.name)
          .font(.system(size: 14))
          .foregroundColor(
            active
              ? themeManager.color("c-primary-font-active")
              : themeManager.color("c-font")
          )
          .lineLimit(1)
          .padding(.leading, 6)
        Spacer(minLength: 0)
      }
      .padding(.leading, 5)
      .padding(.trailing, 10)
      .padding(.vertical, 10)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    // 长按 Menu（对照 ListMenu：播放/收藏）
    .contextMenu {
      Button {
        onPlay(board)
      } label: {
        Label(i18n.t("play"), systemImage: "play")
      }
      Button {
        onCollect(board)
      } label: {
        Label(i18n.t("collect"), systemImage: "heart")
      }
    }
  }
}

// MARK: - Preview

#Preview {
  let container = PreviewContainer.make()
  let board = previewBoard()
  return BoardsDrawer(
    boards: [board],
    activeId: LeaderboardViewModel.androidId(board),
    onSelect: { _ in },
    onPlay: { _ in },
    onCollect: { _ in }
  )
  .previewEnvironment(container)
}
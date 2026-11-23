import SwiftUI

/// 我的列表导航抽屉内容，复刻 Android `Mylist/MyList/List.tsx`：
/// 行高 40，chevron（当前列表 c-primary 高亮）+ 列表名 + ⋮（开管理菜单）。
/// 列表顺序：default → love → 用户自建 → temp（当前播放队列，显示队列歌曲数）。
/// 宽度由父视图约束（82% 上限 400，对照 Mylist/index.tsx:55）。
struct MyListDrawer: View {
  let activeListID: String
  @ObservedObject var playback: PlaybackController
  var onSelect: (String) -> Void
  var onManage: (String) -> Void

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  var body: some View {
    ScrollView(showsIndicators: false) {
      LazyVStack(spacing: 0) {
        row(id: UserLibraryStore.defaultID, name: i18n.t("list_name_default"))
        row(id: UserLibraryStore.loveID, name: i18n.t("list_name_love"))
        ForEach(library.userPlaylists) { playlist in
          row(id: playlist.id, name: playlist.name)
        }
        row(
          id: UserLibraryStore.tempID,
          name: i18n.t("list_name_temp"),
          count: playback.queue.count
        )
      }
      .padding(.vertical, 4)
    }
    .background(themeManager.color("c-content-background").ignoresSafeArea())
  }

  private func row(id: String, name: String, count: Int? = nil) -> some View {
    let active = id == activeListID
    let color = themeManager.color(active ? "c-primary" : "c-font")
    return HStack(spacing: 0) {
      Button {
        onSelect(id)
      } label: {
        HStack(spacing: 5) {
          if active {
            Image(systemName: "chevron.right")
              .font(.system(size: 12, weight: .semibold))
              .foregroundColor(color)
          }
          Text(name)
            .font(.system(size: 14))
            .foregroundColor(color)
            .lineLimit(1)
          if let count {
            Text("\(count)")
              .font(.system(size: 11))
              .foregroundColor(themeManager.color("c-font-label"))
          }
          Spacer(minLength: 0)
        }
        .padding(.leading, 8)
        .frame(height: 40)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      Button {
        onManage(id)
      } label: {
        // dots-vertical：SF Symbol 无竖排 ellipsis，用文字字形（同 OnlineSongRow）
        Text("⋮")
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-350"))
          .frame(width: 36, height: 40)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .padding(.trailing, 5)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return MyListDrawer(
    activeListID: UserLibraryStore.defaultID,
    playback: container.playback,
    onSelect: { _ in },
    onManage: { _ in }
  )
  .previewEnvironment(container)
}
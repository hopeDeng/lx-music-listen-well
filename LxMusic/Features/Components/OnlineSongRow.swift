import SwiftUI

/// 在线歌曲行，复刻 Android `components/OnlineList/ListItem.tsx`：
/// 行高 54、无封面；序号(宽38/13号/c-300) → 歌名(15号) + 二行(音质徽章→音源徽章→歌手·专辑 11号/c-500)
/// → 时长(12号/c-250) → ⋮(12号/c-350)。多选选中背景 c-primary-background-hover。
/// 与 Android 一致：无“当前播放”高亮态。点击/长按/菜单回调外抛，供 OnlineListView 装配。
struct OnlineSongRow: View {
  let song: OnlineSong
  let index: Int
  /// 是否显示音源徽章（聚合 all 源时由调用方强制 true）
  var showSource: Bool = true
  var isSelected: Bool = false
  var onTap: () -> Void = {}
  var onLongPress: () -> Void = {}
  var onMenu: () -> Void = {}

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var settings: LxSettings
  @State private var longPressTriggered = false

  private var badge: LxQualityBadge { LxQualityBadge.from(song.raw) }

  private var singerText: String {
    if settings.bool("list.isShowAlbumName"),
       let album = song.albumName, !album.isEmpty {
      return "\(song.singer) · \(album)"
    }
    return song.singer
  }

  var body: some View {
    HStack(spacing: 0) {
      // 左侧可点区（序号 + 信息 + 时长），对应 Android listItemLeft
      HStack(spacing: 0) {
        Text("\(index + 1)")
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-300"))
          .frame(width: 38)

        VStack(alignment: .leading, spacing: 2) {
          Text(song.name)
            .font(.system(size: 15))
            .foregroundColor(themeManager.color("c-font"))
            .lineLimit(1)
            .truncationMode(.tail)

          HStack(spacing: 5) {
            if badge != .none {
              Text(badge.text)
                .font(.system(size: 9))
                .foregroundColor(themeManager.color(badge.isSecondary ? "c-badge-secondary" : "c-badge-tertiary"))
                .fixedSize()
            }
            if showSource {
              Text(song.source)
                .font(.system(size: 9))
                .foregroundColor(themeManager.color("c-badge-tertiary"))
                .fixedSize()
            }
            Text(singerText)
              .font(.system(size: 11))
              .foregroundColor(themeManager.color("c-500"))
              .lineLimit(1)
              .truncationMode(.tail)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 2)

        if settings.bool("list.isShowInterval"), let interval = song.interval {
          Text(interval)
            .font(.system(size: 12))
            .foregroundColor(themeManager.color("c-250"))
            .lineLimit(1)
            .fixedSize()
        }
      }
      .contentShape(Rectangle())
      .onLongPressGesture(minimumDuration: 0.4) {
        longPressTriggered = true
        onLongPress()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
          longPressTriggered = false
        }
      }
      .onTapGesture {
        guard !longPressTriggered else {
          longPressTriggered = false
          return
        }
        onTap()
      }

      // ⋮ 菜单按钮，对应 Android moreButton（左右 padding 16）。
      // SF Symbol 无 "ellipsis.vertical"，用文字字形保证可见。
      Button(action: onMenu) {
        Text("⋮")
          .font(.system(size: 16))
          .foregroundColor(themeManager.color("c-350"))
          .padding(.horizontal, 16)
          .frame(maxHeight: .infinity)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .frame(height: 54)
    .background(isSelected ? themeManager.color("c-primary-background-hover") : Color.clear)
  }
}

// MARK: - Preview

#Preview {
  let container = PreviewContainer.make()
  return OnlineSongRow(song: previewSong("s1", "晴天", "周杰伦"), index: 0)
    .previewEnvironment(container)
}
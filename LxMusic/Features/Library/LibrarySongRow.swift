import SwiftUI

struct LibrarySongRow: View {
  let song: MusicInfo
  var index: Int?
  var isCurrent = false
  var isLoading = false
  var isLoved: Bool
  var onPlay: () -> Void
  var onPlayNext: () -> Void
  var onToggleLove: () -> Void
  var onRemove: (() -> Void)?
  var removeTitle = "从歌单移除"

  @State private var showShare = false

  var body: some View {
    HStack(spacing: 12) {
      Button(action: onPlay) {
        HStack(spacing: 12) {
          ZStack(alignment: .topLeading) {
            CoverImage(url: song.picUrl, size: 46, radius: 10, seed: song.id)

            if let index {
              Text("\(index)")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(isCurrent ? Color.black.opacity(0.8) : .white)
                .frame(minWidth: 14)
                .padding(.horizontal, 3)
                .padding(.vertical, 1.5)
                .background(isCurrent ? LxTheme.cyan : Color.black.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                .padding(3)
            }
          }

          VStack(alignment: .leading, spacing: 4) {
            Text(song.name)
              .font(.system(size: 14.5, weight: isCurrent ? .semibold : .regular))
              .foregroundColor(isCurrent ? LxTheme.cyan : LxTheme.text)
              .lineLimit(1)
            HStack(spacing: 6) {
              SourceBadge(source: song.source)
              Text(song.singer)
                .font(.system(size: 11.5))
                .foregroundColor(LxTheme.faint)
                .lineLimit(1)
            }
          }
          Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      if isLoading {
        ProgressView().tint(LxTheme.dim)
      } else {
        Menu {
          Button {
            onToggleLove()
          } label: {
            Label(isLoved ? "取消收藏" : "收藏", systemImage: isLoved ? "heart.slash" : "heart")
          }
          Button {
            onPlayNext()
          } label: {
            Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
          }
          Button {
            showShare = true
          } label: {
            Label("分享", systemImage: "square.and.arrow.up")
          }
          if let onRemove {
            Button(role: .destructive, action: onRemove) {
              Label(removeTitle, systemImage: removeTitle.contains("删除") ? "trash" : "minus.circle")
            }
          }
        } label: {
          Image(systemName: "ellipsis")
            .font(.system(size: 14))
            .foregroundColor(LxTheme.faint)
            .frame(width: 30, height: 30)
            .contentShape(Rectangle())
        }
      }
    }
    .padding(.vertical, 7)
    .sheet(isPresented: $showShare) {
      ShareSheet(items: ["\(song.name) - \(song.singer)"])
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  let song = MusicInfo(
    id: "p1", name: "晴天", singer: "周杰伦", source: "wy",
    interval: "04:29", albumName: "叶惠美"
  )
  return LibrarySongRow(
    song: song,
    index: 1,
    isCurrent: false,
    isLoved: true,
    onPlay: {},
    onPlayNext: {},
    onToggleLove: {},
    onRemove: {}
  )
  .previewEnvironment(container)
}

import SwiftUI

/// 底部迷你播放条，复刻 Android `src/components/player/PlayerBar/`：
/// 左封面（圆角）、中歌名/歌手、右上一曲/播放暂停/下一曲 + 播放模式小图标，
/// 底部约 2pt 细进度条，可拖动 seek（受 `common.allowProgressBarSeek` 控制）。
/// 点击主体打开播放详情。无歌曲时隐藏。
struct LxPlayerBar: View {
  @ObservedObject var player: PlayerEngine
  @ObservedObject var playback: PlaybackController
  let onTap: () -> Void

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var settings: LxSettings

  @State private var dragFraction: Double?

  var body: some View {
    if let current = player.current {
      VStack(spacing: 0) {
        HStack(spacing: 10) {
          cover(current)

          VStack(alignment: .leading, spacing: 2) {
            Text(current.name)
              .font(.system(size: 14, weight: .medium))
              .foregroundColor(themeManager.color("c-font"))
              .lineLimit(1)
            Text(current.singer)
              .font(.system(size: 11))
              .foregroundColor(themeManager.color("c-font-label"))
              .lineLimit(1)
          }
          .frame(maxWidth: .infinity, alignment: .leading)

          controlButton("backward.fill", size: 16, tint: themeManager.color("c-font")) {
            playback.playPrevious()
          }
          controlButton(
            player.state.isPlaying ? "pause.fill" : "play.fill",
            size: 22,
            tint: themeManager.color("c-primary")
          ) {
            player.toggle()
          }
          controlButton("forward.fill", size: 16, tint: themeManager.color("c-font")) {
            playback.playNext()
          }
          controlButton(playback.playMode.symbol, size: 14, tint: themeManager.color("c-font-label")) {
            playback.playMode = playback.playMode.next
          }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)

        progressBar
      }
      .background(
        themeManager.color("c-content-background").opacity(0.96)
          .background(.ultraThinMaterial)
      )
      .overlay(alignment: .top) {
        Rectangle()
          .fill(themeManager.color("c-font-label").opacity(0.15))
          .frame(height: 0.5)
      }
    }
  }

  // MARK: - 进度条

  private var progress: Double {
    guard player.state.duration > 0 else { return 0 }
    return min(max(player.state.currentTime / player.state.duration, 0), 1)
  }

  private var progressBar: some View {
    GeometryReader { geometry in
      let fraction = dragFraction ?? progress
      ZStack(alignment: .bottomLeading) {
        Rectangle()
          .fill(themeManager.color("c-font-label").opacity(0.2))
          .frame(height: 2)
        Rectangle()
          .fill(themeManager.color("c-primary"))
          .frame(width: max(0, geometry.size.width * fraction), height: 2)
      }
      .frame(maxHeight: .infinity, alignment: .bottom)
      .contentShape(Rectangle())
      .gesture(seekGesture(width: geometry.size.width))
    }
    .frame(height: 12)
  }

  private func seekGesture(width: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: 0)
      .onChanged { value in
        guard settings.bool("common.allowProgressBarSeek"), width > 0,
              player.state.duration > 0 else { return }
        dragFraction = min(max(value.location.x / width, 0), 1)
      }
      .onEnded { value in
        guard settings.bool("common.allowProgressBarSeek"), width > 0,
              player.state.duration > 0 else {
          dragFraction = nil
          return
        }
        let fraction = min(max(value.location.x / width, 0), 1)
        player.seek(to: fraction * player.state.duration)
        dragFraction = nil
      }
  }

  // MARK: - 子视图

  private func controlButton(
    _ symbol: String,
    size: CGFloat,
    tint: Color,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: size, weight: .medium))
        .foregroundColor(tint)
        .frame(width: 30, height: 34)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func cover(_ song: MusicInfo) -> some View {
    ZStack {
      if let url = song.picUrl, let parsed = URL(string: url), !url.isEmpty {
        AsyncImage(url: parsed) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
          } else {
            LxTheme.placeholderGradient(for: song.id)
          }
        }
      } else {
        LxTheme.placeholderGradient(for: song.id)
      }
    }
    .frame(width: 40, height: 40)
    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 8, style: .continuous)
        .stroke(themeManager.color("c-font-label").opacity(0.15), lineWidth: 0.5)
    )
  }
}
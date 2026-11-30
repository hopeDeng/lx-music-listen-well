import SwiftUI

/// 底部迷你播放条，复刻 Android `src/components/player/PlayerBar/`：
/// 顶部 2pt 细进度线（c-primary，`common.allowProgressBarSeek` 决定可拖/只读），
/// 左封面（圆角）、中歌名/歌手 + 当前时间/总时长（点击进详情）、右播放暂停+下一曲
/// （对照 PlayerBar/components/ControlBtn.tsx：竖屏仅 Toggle+Next）。
/// 始终显示；无歌曲时显示友好提示。
struct LxPlayerBar: View {
  @ObservedObject var player: PlayerEngine
  @ObservedObject var playback: PlaybackController
  let onTap: () -> Void
  let onJumpList: (() -> Void)?
  let onOpenQueue: () -> Void

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var settings: LxSettings

  @State private var dragFraction: Double?

  var body: some View {
    VStack(spacing: 0) {
      if player.current != nil { progressBar }

      if let current = player.current {
        HStack(spacing: 10) {
          Button {
            onTap()
          } label: {
            HStack(spacing: 10) {
              cover(current)

              VStack(alignment: .leading, spacing: 2) {
                Text(MusicNameFormatter.title(
                  template: settings.string("download.fileName").isEmpty
                    ? "歌名 - 歌手" : settings.string("download.fileName"),
                  song: current
                ))
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(themeManager.color("c-font-label"))
                .lineLimit(1)

                HStack(spacing: 4) {
                  if let sourceName = playback.currentPlayedSourceName, !sourceName.isEmpty {
                    Text(sourceName)
                      .font(.system(size: 9))
                      .foregroundColor(themeManager.color("c-primary"))
                      .lineLimit(1)
                      .truncationMode(.tail)
                      .frame(maxWidth: 96, alignment: .leading)
                      .padding(.horizontal, 5)
                      .padding(.vertical, 1)
                      .background(Capsule().fill(themeManager.color("c-primary").opacity(0.12)))
                  }

                  Text("\(formatTime(player.state.currentTime))/\(durationText(current))")
                    .font(.system(size: 11))
                    .foregroundColor(themeManager.color("c-font-label").opacity(0.75))
                    .lineLimit(1)
                }
              }
              .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)

          controlButton(
            player.state.isPlaying ? "pause.fill" : "play.fill",
            size: 22,
            tint: themeManager.color("c-primary")
          ) {
            player.toggle()
          }
          controlButton("forward.fill", size: 22, tint: themeManager.color("c-primary")) {
            playback.playNext()
          }
          Button(action: onOpenQueue) {
            Image(systemName: "list.bullet")
              .renderingMode(.template)
              .resizable()
              .scaledToFit()
              .frame(width: 19, height: 19)
              .foregroundColor(themeManager.color("c-font-label"))
              .frame(width: 36, height: 36)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
      } else {
        HStack(spacing: 10) {
          Image(systemName: "music.note")
            .font(.system(size: 18))
            .foregroundColor(themeManager.color("c-font-label"))
            .frame(width: 40, height: 40)

          Text("暂无播放歌曲，去挑选喜欢的音乐吧")
            .font(.system(size: 13))
            .foregroundColor(themeManager.color("c-font-label"))
            .frame(maxWidth: .infinity, alignment: .leading)

          controlButton("play.fill", size: 22, tint: themeManager.color("c-font-label").opacity(0.5)) {}
            .disabled(true)
          controlButton("forward.fill", size: 22, tint: themeManager.color("c-font-label").opacity(0.5)) {}
            .disabled(true)
          Button(action: onOpenQueue) {
            Image(systemName: "list.bullet")
              .renderingMode(.template)
              .resizable()
              .scaledToFit()
              .frame(width: 19, height: 19)
              .foregroundColor(themeManager.color("c-font-label").opacity(0.5))
              .frame(width: 36, height: 36)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
      }
    }
    .background(
      themeManager.color("c-content-background").opacity(0.96)
      .background(.ultraThinMaterial)
      .ignoresSafeArea(edges: .bottom)
    )
  }

  // MARK: - 进度条

  private var progress: Double {
    guard player.state.duration > 0 else { return 0 }
    return min(max(player.state.currentTime / player.state.duration, 0), 1)
  }

  private var progressBar: some View {
    GeometryReader { geometry in
      let fraction = dragFraction ?? progress
      ZStack(alignment: .topLeading) {
        Rectangle()
          .fill(themeManager.color("c-font-label").opacity(0.2))
          .frame(height: 2)
        Rectangle()
          .fill(themeManager.color("c-primary"))
          .frame(width: max(0, geometry.size.width * fraction), height: 2)
      }
      .frame(maxHeight: .infinity, alignment: .top)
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

  /// 统一走 CoverArt 的封面回退逻辑（picUrl → meta.img → 占位），避免直接用 AsyncImage 时封面空白。
  private func cover(_ song: MusicInfo) -> some View {
    CoverArt(url: coverURL(for: song), seed: song.id, radius: 8)
      .frame(width: 40, height: 40)
  }

  private func coverURL(for song: MusicInfo) -> String? {
    if let pic = song.picUrl, !pic.isEmpty { return pic }
    if let img = song.meta["img"]?.stringValue, !img.isEmpty { return img }
    return song.meta["picUrl"]?.stringValue
  }

  private func durationText(_ song: MusicInfo) -> String {
    if player.state.duration > 0 { return formatTime(player.state.duration) }
    if let interval = song.interval, !interval.isEmpty { return interval }
    return "00:00"
  }

  private func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else { return "00:00" }
    let total = Int(seconds)
    return String(format: "%02d:%02d", total / 60, total % 60)
  }
}

#Preview {
  let container = PreviewContainer.make()
  let song = MusicInfo(
    id: "preview-1",
    name: "晴天",
    singer: "周杰伦",
    source: "wy",
    interval: "04:29",
    albumName: "叶惠美"
  )
  container.player.play(song, url: URL(fileURLWithPath: "/tmp/lx-preview.mp3"))
  return LxPlayerBar(
    player: container.player,
    playback: container.playback,
    onTap: {},
    onJumpList: {},
    onOpenQueue: {}
  )
  .previewEnvironment(container)
}

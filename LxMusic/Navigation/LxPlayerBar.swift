import SwiftUI

/// 底部迷你播放条，复刻 Android `src/components/player/PlayerBar/`：
/// 顶部 2pt 细进度线（c-primary，`common.allowProgressBarSeek` 决定可拖/只读），
/// 左封面（圆角）、中歌名/歌手（点击进详情）、右播放暂停+下一曲
/// （对照 PlayerBar/components/ControlBtn.tsx：竖屏仅 Toggle+Next）。
/// 无歌曲时隐藏。
struct LxPlayerBar: View {
  @ObservedObject var player: PlayerEngine
  @ObservedObject var playback: PlaybackController
  let onTap: () -> Void
  let onJumpList: (() -> Void)?
  let onOpenQueue: () -> Void

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var settings: LxSettings

  @State private var dragFraction: Double?
  @State private var keyboardShown = false

  var body: some View {
    Group {
      if settings.bool("common.autoHidePlayBar") && keyboardShown {
        EmptyView()
      } else if let current = player.current {
        VStack(spacing: 0) {
          progressBar

          HStack(spacing: 10) {
            cover(current)

            Text(MusicNameFormatter.title(
              template: settings.string("download.fileName").isEmpty
                ? "歌名 - 歌手" : settings.string("download.fileName"),
              song: current
            ))
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(themeManager.color("c-font-label"))
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)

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
            Button(action: onOpenQueue) {
              Image("QueueList")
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
          .padding(.vertical, 8)
          .padding(.bottom, 14)
          .contentShape(Rectangle())
          .gesture(
            LongPressGesture(minimumDuration: 0.4)
              .onEnded { _ in
                if playback.currentListID != nil { onJumpList?() }
              }
              .exclusively(before: TapGesture().onEnded { onTap() })
          )
        }
        .background(
          themeManager.color("c-content-background").opacity(0.96)
            .background(.ultraThinMaterial)
            .ignoresSafeArea(edges: .bottom)
        )
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
      keyboardShown = true
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
      keyboardShown = false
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
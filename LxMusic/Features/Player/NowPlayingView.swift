import SwiftUI
import UIKit

/// 播放详情页（中间区恢复自 79cf0fa）：
/// Header（返回/歌名歌手/定时/设置）+ 旋转黑胶唱片 + 固定高度歌词
/// + 底部 Player（PlayInfo 进度 → ControlBtn 三大按钮 → MoreBtn 四按钮）。
/// 歌词内容沿用现有 LyricView；底部入口含全屏歌词与评论页。
struct NowPlayingView: View {
  @ObservedObject var playback: PlaybackController
  @ObservedObject var player: PlayerEngine
  @ObservedObject var sourceManager: ScriptSourceManager
  let onlineService: OnlineSourceService
  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var sleepTimer: SleepTimer

  @State private var isSeeking = false
  @State private var seekTime: Double = 0
  @State private var showSetting = false
  @State private var showTimeout = false
  @State private var showAddTo = false
  @State private var showSoundEffect = false
  @State private var showComments = false
  @State private var showLyricDetail = false
  @State private var showQueue = false
  @State private var showShare = false
  @State private var showShareCopied = false
  @State private var angle: Double = 0

  private let ticker = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

  private var currentSong: MusicInfo? {
    playback.current ?? player.current
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      middleStage
      playerSection
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .overlay(alignment: .top) {
      if let toast = playback.toast {
        Text(i18n.t(toast))
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(themeManager.color("c-font"))
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .background(themeManager.color("c-content-background").opacity(0.96))
          .clipShape(Capsule())
          .overlay(Capsule().stroke(themeManager.color("c-line"), lineWidth: 1))
          .padding(.top, 8)
          .transition(.move(edge: .top).combined(with: .opacity))
          .task {
            let id = playback.toastID
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if playback.toastID == id {
              playback.toast = nil
              playback.toastID = nil
            }
          }
      }
    }
    .animation(.easeInOut(duration: 0.2), value: playback.toast)
    .onReceive(ticker) { _ in
      guard player.state.isPlaying else { return }
      angle = (angle + 0.3).truncatingRemainder(dividingBy: 360)
    }
    .onChange(of: player.current?.id) { _ in
      angle = 0
    }
    .sheet(isPresented: $showSetting) {
      PlayerSettingPopup(playback: playback)
    }
    .sheet(isPresented: $showTimeout) {
      TimeoutExitSheet(timer: sleepTimer)
    }
    .sheet(isPresented: $showAddTo) {
      if let song = currentSong {
        AddToPlaylistSheet(songs: [OnlineSong(musicInfo: song)])
      }
    }
    .sheet(isPresented: $showSoundEffect) {
      SoundEffectSheet()
    }
    .sheet(isPresented: $showQueue) {
      PlayerQueueSheet(playback: playback)
    }
    .sheet(isPresented: $showShare) {
      ShareSheet(items: [shareText])
    }
    .alert(i18n.t("copy_name_tip"), isPresented: $showShareCopied) {
      Button(i18n.t("ok"), role: .cancel) {}
    }
    .sheet(isPresented: $showComments) {
      if let song = currentSong {
        CommentView(song: song, service: onlineService, playbackSong: { currentSong })
          .environmentObject(themeManager)
          .environmentObject(i18n)
      }
    }
    .fullScreenCover(isPresented: $showLyricDetail) {
      LyricDetailView(playback: playback, player: player)
        .environmentObject(settings)
        .environmentObject(themeManager)
        .environmentObject(i18n)
    }
  }

  // MARK: - Header（对照 Vertical/components/Header.tsx:45-55）

  private var header: some View {
    HStack(spacing: 0) {
      HStack(spacing: 4) {
        Button {
          dismiss()
        } label: {
          Image(systemName: "chevron.left")
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(themeManager.color("c-font"))
            .frame(width: 40, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        Color.clear.frame(width: 40, height: 44)
      }
      .frame(width: 124)

      VStack(spacing: 2) {
        Text(currentSong?.name ?? "")
          .font(.system(size: 16))
          .foregroundColor(themeManager.color("c-font"))
          .lineLimit(1)
        Text(currentSong?.singer ?? "")
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
          .lineLimit(1)
      }
      .frame(maxWidth: .infinity)
      .multilineTextAlignment(.center)
      .allowsHitTesting(false)

      HStack(spacing: 4) {
        Button {
          showTimeout = true
        } label: {
          VStack(spacing: 1) {
            Image(systemName: "timer")
              .font(.system(size: 17, weight: .medium))
              .foregroundColor(
                sleepTimer.isActive
                  ? themeManager.color("c-primary")
                  : themeManager.color("c-font")
              )
            if sleepTimer.isActive {
              Text(sleepTimer.remainingText)
                .font(.system(size: 9))
                .foregroundColor(themeManager.color("c-primary"))
            }
          }
          .frame(width: 40, height: 44)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        Button {
          showSetting = true
        } label: {
          Image(systemName: "slider.horizontal.3")
            .font(.system(size: 17, weight: .medium))
            .foregroundColor(themeManager.color("c-font"))
            .frame(width: 40, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        Button {
          performShare()
        } label: {
          Image(systemName: "square.and.arrow.up")
            .font(.system(size: 17, weight: .medium))
            .foregroundColor(themeManager.color("c-font"))
            .frame(width: 40, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
      .frame(width: 124)
    }
    .padding(.horizontal, 8)
  }

  // MARK: - 中间展示区（黑胶 + 歌词）

  private var middleStage: some View {
    GeometryReader { geometry in
      let side = min(geometry.size.width - 100, 300)
      let discOccupiedHeight = side + 32 + 12
      let lyricHeight = max(60, geometry.size.height - discOccupiedHeight - 20)

      VStack(spacing: 0) {
        disc(side: side)

        Spacer(minLength: 10)

        LyricView(
          lyric: playback.lyric,
          currentTime: player.state.currentTime,
          offset: playback.lyricOffset,
          allowsDragSeek: false,
          onSeek: { _ in },
          onLineTap: { _ in showLyricDetail = true }
        )
        .frame(height: lyricHeight)
        .clipped()

        Spacer(minLength: 10)
      }
      .padding(.horizontal, 24)
    }
  }

  private func disc(side: CGFloat) -> some View {
    ZStack {
      Circle()
        .stroke(Color.white.opacity(0.07), lineWidth: 1)
        .frame(width: side + 32, height: side + 32)

      ZStack {
        if let song = currentSong,
           let url = song.picUrl,
           let parsed = URL(string: url),
           !url.isEmpty
        {
          AsyncImage(url: parsed) { phase in
            ZStack {
              LxTheme.placeholderGradient(for: song.id)
              if case .success(let image) = phase {
                image.resizable().scaledToFill().frame(width: side - 10, height: side - 10).clipShape(Circle())
                vinylLayers(side: side, showCenterLabel: false)
              } else {
                vinylLayers(side: side, showCenterLabel: true)
              }
            }
          }
        } else {
          ZStack {
            LxTheme.placeholderGradient(for: currentSong?.id ?? "")
            vinylLayers(side: side, showCenterLabel: true)
          }
        }
      }
      .frame(width: side, height: side)
      .clipShape(Circle())
      .shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 0)
      .rotationEffect(.degrees(angle))
    }
    .frame(width: side + 32, height: side + 32)
    .padding(.top, 12)
  }

  @ViewBuilder
  private func vinylLayers(side: CGFloat, showCenterLabel: Bool) -> some View {
    VinylGrooves()

    Circle()
      .fill(
        LinearGradient(
          gradient: Gradient(colors: [
            Color.white.opacity(0.09),
            Color.white.opacity(0.02),
            Color.clear
          ]),
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
      )
      .blendMode(.screen)

    Circle()
      .fill(
        RadialGradient(
          colors: [
            Color.black.opacity(0.05),
            Color.black.opacity(0.18),
            Color.black.opacity(0.4)
          ],
          center: .center,
          startRadius: side * 0.1,
          endRadius: side * 0.5
        )
      )

    if showCenterLabel {
      Circle()
        .fill(Color(hex: 0x14141F))
        .frame(width: side * 0.34, height: side * 0.34)
        .overlay(
          Circle().stroke(Color.white.opacity(0.06), lineWidth: 5)
        )
        .overlay(
          Image(systemName: "music.note")
            .font(.system(size: side * 0.1, weight: .medium))
            .foregroundColor(Color(hex: 0xA78BFA))
        )
    }
  }

  // MARK: - 底部 Player（对照 Vertical/Player/index.tsx:14-18）

  private var playerSection: some View {
    VStack(spacing: 0) {
      playInfo
      controlButtons
      moreButtons
    }
    .padding(.horizontal, 15)
    .padding(.top, 5)
    .padding(.bottom, 15)
  }

  /// PlayInfo（对照 PlayInfo.tsx:31-41）：拖动 seek + 当前时间/状态字/总时长
  private var playInfo: some View {
    let duration = max(player.state.duration, 0)
    let value = isSeeking ? seekTime : player.state.currentTime

    return VStack(spacing: 2) {
      Slider(
        value: Binding(
          get: { min(value, max(duration, 0.01)) },
          set: { seekTime = $0 }
        ),
        in: 0...max(duration, 0.01),
        onEditingChanged: { editing in
          if editing {
            isSeeking = true
            seekTime = player.state.currentTime
          } else {
            player.seek(to: seekTime)
            isSeeking = false
          }
        }
      )
      .tint(themeManager.color("c-primary"))
      .disabled(duration <= 0)

      HStack(spacing: 10) {
        Text(formatTime(value))
        Text(statusText)
          .lineLimit(1)
          .frame(maxWidth: .infinity)
        Text(formatTime(duration))
      }
      .font(.system(size: 12))
      .foregroundColor(themeManager.color("c-font-label"))
    }
  }

  /// 状态字（对照 Player/components/Status.tsx）：加载中/错误；
  /// 缓冲状态引擎暂未暴露（Backlog）。
  private var statusText: String {
    if playback.loadingSongID != nil {
      return i18n.t("player__loading")
    }
    if playback.errorMessage != nil {
      return i18n.t("player__error")
    }
    return ""
  }

  /// ControlBtn（对照 ControlBtn.tsx:59-64）：仅 上一曲/播放暂停/下一曲
  private var controlButtons: some View {
    HStack {
      Spacer()
      Button {
        playback.playPrevious()
      } label: {
        Image(systemName: "backward.fill")
          .font(.system(size: 32))
          .foregroundColor(themeManager.color("c-font"))
          .frame(width: 56, height: 56)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      Spacer()

      Button {
        player.toggle()
      } label: {
        ZStack {
          Circle()
            .fill(themeManager.color("c-primary"))
            .frame(width: 56, height: 56)
          Image(systemName: player.state.isPlaying ? "pause.fill" : "play.fill")
            .font(.system(size: 24, weight: .bold))
            .foregroundColor(.white)
        }
      }
      .buttonStyle(.plain)

      Spacer()

      Button {
        playback.playNext()
      } label: {
        Image(systemName: "forward.fill")
          .font(.system(size: 32))
          .foregroundColor(themeManager.color("c-font"))
          .frame(width: 56, height: 56)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      Spacer()
    }
    .padding(.vertical, 18)
  }

  /// MoreBtn：播放队列/收藏到/音效/模式/评论
  private var moreButtons: some View {
    HStack(spacing: 0) {
      moreButtonAsset("QueueList") {
        showQueue = true
      }
      moreButton(icon: "text.badge.plus") {
        showAddTo = true
      }
      moreButton(icon: "waveform.path.ecg") {
        showSoundEffect = true
      }
      moreButton(icon: playback.playMode.symbol) {
        // 按序循环 5 模式（didSet 写 player.togglePlayMethod）
        playback.playMode = playback.playMode.next
      }
      moreButton(icon: "bubble.right") {
        showComments = true
      }
    }
  }

  private func moreButtonAsset(
    _ name: String,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(name)
        .renderingMode(.template)
        .font(.system(size: 19))
        .foregroundColor(themeManager.color("c-font"))
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func moreButton(
    icon: String,
    disabled: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 19))
        .foregroundColor(themeManager.color(disabled ? "c-450" : "c-font"))
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(disabled)
  }

  private var shareText: String {
    guard let song = currentSong else { return "" }
    let format = settings.string("download.fileName")
    let title = format
      .replacingOccurrences(of: "歌手", with: song.singer)
      .replacingOccurrences(of: "歌名", with: song.name)
    let detail = OnlineSong(musicInfo: song).detailPageURL().map(\.absoluteString) ?? ""
    return detail.isEmpty ? title : "\(title)\n\(detail)"
  }

  private func performShare() {
    if settings.string("common.shareType") == "clipboard" {
      UIPasteboard.general.string = shareText
      showShareCopied = true
    } else {
      showShare = true
    }
  }

  private func formatTime(_ time: Double) -> String {
    guard time.isFinite, time > 0 else { return "00:00" }
    let total = Int(time.rounded())
    return String(format: "%02d:%02d", total / 60, total % 60)
  }
}

struct VinylGrooves: View {
  var body: some View {
    Canvas { context, size in
      let center = CGPoint(x: size.width / 2, y: size.height / 2)
      let maxRadius = min(size.width, size.height) / 2
      var radius: CGFloat = 4
      while radius < maxRadius {
        let rect = CGRect(
          x: center.x - radius,
          y: center.y - radius,
          width: radius * 2,
          height: radius * 2
        )
        context.stroke(
          Path(ellipseIn: rect),
          with: .color(Color.black.opacity(0.12)),
          lineWidth: 0.6
        )

        let highlightRadius = radius + 2
        if highlightRadius <= maxRadius {
          let highlightRect = CGRect(
            x: center.x - highlightRadius,
            y: center.y - highlightRadius,
            width: highlightRadius * 2,
            height: highlightRadius * 2
          )
          context.stroke(
            Path(ellipseIn: highlightRect),
            with: .color(Color.white.opacity(0.035)),
            lineWidth: 0.5
          )
        }

        radius += 4
      }
    }
    .allowsHitTesting(false)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return NowPlayingView(
    playback: container.playback,
    player: container.player,
    sourceManager: container.sourceManager,
    onlineService: container.onlineService
  )
  .previewEnvironment(container)
}

#Preview("黑胶纹理") {
  VinylGrooves()
    .frame(width: 246, height: 246)
}

import SwiftUI
import UIKit

/// 播放详情页（对照 Android `screens/PlayDetail/Vertical/index.tsx:73-94`）：
/// Header（返回/歌名歌手/定时/设置）+ PagerView 双页（0 封面 Pic / 1 歌词 Lyric）
/// + 底部 Player（PlayInfo 进度 → ControlBtn 三大按钮 → MoreBtn 四按钮）。
/// 歌词页 keepAwake（isIdleTimerDisabled），离开恢复。
/// 歌词页内容沿用现有 LyricView（T5 重建）；桌面歌词/评论置灰（Backlog）。
struct NowPlayingView: View {
  @ObservedObject var playback: PlaybackController
  @ObservedObject var player: PlayerEngine
  @ObservedObject var sourceManager: ScriptSourceManager
  @Environment(\.dismiss) private var dismiss
  @Environment(\.onlineSourceService) private var onlineSourceService
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var sleepTimer: SleepTimer

  @State private var pageIndex = 0
  @State private var isSeeking = false
  @State private var seekTime: Double = 0
  @State private var showSetting = false
  @State private var showTimeout = false
  @State private var showAddTo = false
  @State private var showComments = false
  /// user-api pic action 解析出的封面；nil 时回退 song.picUrl。
  @State private var coverURL: URL?

  private var currentSong: MusicInfo? {
    playback.current ?? player.current
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      pager
      playerSection
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .onChange(of: pageIndex) { index in
      // 对照 Android Vertical/index.tsx onPageSelected：歌词页 keepAwake
      UIApplication.shared.isIdleTimerDisabled = index == 1
    }
    .onDisappear {
      UIApplication.shared.isIdleTimerDisabled = false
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
    .sheet(isPresented: $showComments) {
      if let service = onlineSourceService, let song = currentSong {
        CommentView(song: song, service: service, playbackSong: { currentSong })
          .environmentObject(themeManager)
          .environmentObject(i18n)
      }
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
      .frame(width: 84)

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
      }
      .frame(width: 84)
    }
    .padding(.horizontal, 8)
  }

  // MARK: - 双页滑动（0 封面 / 1 歌词）

  private var pager: some View {
    TabView(selection: $pageIndex) {
      coverPage
        .tag(0)
      lyricPage
        .tag(1)
    }
    .tabViewStyle(.page(indexDisplayMode: .never))
  }

  /// 封面页（对照 Vertical/Pic.tsx：大图居中，圆角，上下留白）
  private var coverPage: some View {
    GeometryReader { geometry in
      let side = min(geometry.size.width * 0.8, geometry.size.height * 0.86)
      ZStack {
        if let url = coverURL ?? fallbackCoverURL {
          AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
              image.resizable().scaledToFill()
            default:
              coverPlaceholder
            }
          }
        } else {
          coverPlaceholder
        }
      }
      .frame(width: side, height: side)
      .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
      .frame(width: geometry.size.width, height: geometry.size.height)
    }
    .padding(.horizontal, 16)
    .task(id: currentSongKey) {
      await resolveCover()
    }
  }

  /// 内置回退封面：picUrl → meta.img → meta.picUrl（user-api 未激活或 pic 失败时使用）。
  private var fallbackCoverURL: URL? {
    guard let song = currentSong else { return nil }
    let candidates = [song.picUrl, song.meta["img"]?.stringValue, song.meta["picUrl"]?.stringValue]
    for value in candidates {
      guard let value, !value.isEmpty else { continue }
      if let url = URL(string: value) { return url }
    }
    return nil
  }

  private var currentSongKey: String {
    currentSong.map { "\($0.source)_\($0.id)" } ?? ""
  }

  /// 切歌时先清旧封面（立即显示回退图），有激活用户脚本才尝试 pic action；
  /// 内置源路径零开销（hasUserScript=false 直接返回）。
  private func resolveCover() async {
    coverURL = nil
    guard let song = currentSong, sourceManager.hasUserScript else { return }
    let url = await sourceManager.picURL(for: song)
    guard !Task.isCancelled else { return }
    coverURL = url
  }

  private var coverPlaceholder: some View {
    ZStack {
      themeManager.color("c-content-background")
      Image(systemName: "music.note")
        .font(.system(size: 56, weight: .light))
        .foregroundColor(themeManager.color("c-font-label"))
    }
  }

  /// 歌词页：T5 重建内容，本任务沿用现有 LyricView 接口
  private var lyricPage: some View {
    LyricView(
      lyric: playback.lyric,
      currentTime: player.state.currentTime,
      offset: playback.lyricOffset
    ) { time in
      player.seek(to: time)
    }
    .padding(.horizontal, 16)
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

  /// MoreBtn（对照 MoreBtn/index.tsx:10-15）：桌面歌词(置灰)/收藏到/模式/评论(置灰)
  private var moreButtons: some View {
    HStack(spacing: 0) {
      moreButton(icon: "text.alignleft", disabled: true) {
        // 桌面歌词 Backlog（iOS 无悬浮窗，S6+）
      }
      moreButton(icon: "text.badge.plus") {
        showAddTo = true
      }
      moreButton(icon: playback.playMode.symbol) {
        // 按序循环 5 模式（didSet 写 player.togglePlayMethod）
        playback.playMode = playback.playMode.next
      }
      moreButton(icon: "bubble.right", disabled: onlineSourceService == nil) {
        showComments = true
      }
    }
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

  private func formatTime(_ time: Double) -> String {
    guard time.isFinite, time > 0 else { return "00:00" }
    let total = Int(time.rounded())
    return String(format: "%02d:%02d", total / 60, total % 60)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return NowPlayingView(
    playback: container.playback,
    player: container.player,
    sourceManager: container.sourceManager
  )
  .previewEnvironment(container)
}
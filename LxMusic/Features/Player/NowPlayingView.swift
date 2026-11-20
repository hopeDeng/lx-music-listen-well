import SwiftUI

struct NowPlayingView: View {
  @ObservedObject var playback: PlaybackController
  @ObservedObject var player: PlayerEngine
  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var downloads: DownloadService
  @EnvironmentObject private var sleepTimer: SleepTimer
  @Environment(\.onlineSourceService) private var onlineSourceService

  @State private var isSeeking = false
  @State private var seekTime: Double = 0
  @State private var showQueue = false
  @State private var showComments = false
  @State private var angle: Double = 0
  @State private var hintText = ""
  @State private var showShare = false
  @State private var showHint = false
  @State private var showLyricDetail = false
  @State private var showSleepTimer = false

  private let ticker = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        background

        if let song = playback.current ?? player.current {
          content(song, width: geometry.size.width, height: geometry.size.height)
        } else {
          VStack(spacing: 12) {
            Image(systemName: "music.note")
              .font(.system(size: 40))
              .foregroundColor(LxTheme.faint)
            Text("没有正在播放的歌曲")
              .font(.system(size: 14))
              .foregroundColor(LxTheme.dim)
            Button("返回") { dismiss() }
              .font(.system(size: 14))
              .foregroundColor(LxTheme.cyan)
          }
        }
      }
    }
    .onReceive(ticker) { _ in
      guard player.state.isPlaying else { return }
      angle = (angle + 0.3).truncatingRemainder(dividingBy: 360)
    }
    .onChange(of: player.current?.id) { _ in
      angle = 0
    }
    .sheet(isPresented: $showQueue) {
      PlayerQueueSheet(playback: playback)
    }
    .sheet(isPresented: $showSleepTimer) {
      SleepTimerSheet(timer: sleepTimer)
    }
    .fullScreenCover(isPresented: $showLyricDetail) {
      LyricDetailView(playback: playback, player: player)
    }
    .sheet(isPresented: $showComments) {
      if let service = onlineSourceService, let song = currentSong {
        CommentSheet(song: song, service: service)
      }
    }
    .alert("提示", isPresented: $showHint) {
      Button("好", role: .cancel) {}
    } message: {
      Text(hintText)
    }
  }

  private var background: some View {
    ZStack {
      LinearGradient(
        colors: [Color(hex: 0x241640), Color(hex: 0x101020), LxTheme.bg],
        startPoint: .top,
        endPoint: .bottom
      )
      RadialGradient(
        colors: [LxTheme.violet.opacity(0.5), .clear],
        center: UnitPoint(x: 0.5, y: -0.05),
        startRadius: 0,
        endRadius: 320
      )
      .blur(radius: 24)
    }
    .ignoresSafeArea()
  }

  private func content(_ song: MusicInfo, width: CGFloat, height: CGFloat) -> some View {
    let discSide = min(width - 104, 246)
    let lyricHeight = max(88, min(140, height * 0.17))

    return VStack(spacing: 0) {
      topBar(song)

      Spacer(minLength: 8)

      disc(song, side: discSide)

      Spacer(minLength: 10)

      LyricView(
        lyric: playback.lyric,
        currentTime: player.state.currentTime,
        offset: playback.lyricOffset
      ) { time in
        player.seek(to: time)
      }
      .frame(height: lyricHeight)
      .clipped()

      Spacer(minLength: 8)

      progressSection

      controls

      actions
    }
    .padding(.horizontal, 24)
    .padding(.bottom, 10)
  }

  private func topBar(_ song: MusicInfo) -> some View {
    ZStack {
      VStack(spacing: 3) {
        Text(song.name)
          .font(.system(size: 14.5, weight: .semibold))
          .foregroundColor(LxTheme.text)
          .lineLimit(1)
        Text(song.singer)
          .font(.system(size: 11))
          .foregroundColor(LxTheme.dim)
          .lineLimit(1)
      }
      .padding(.horizontal, 44)

      HStack {
        Button {
          dismiss()
        } label: {
          Image(systemName: "chevron.down")
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: 36, height: 36)
            .background(Color.white.opacity(0.08))
            .clipShape(Circle())
        }
        .buttonStyle(.plain)

        Spacer()

        Button {
          showSleepTimer = true
        } label: {
          ZStack(alignment: .topTrailing) {
            Image(systemName: "timer")
              .font(.system(size: 15, weight: .semibold))
              .foregroundColor(.white)
              .frame(width: 36, height: 36)
              .background(Color.white.opacity(0.08))
              .clipShape(Circle())
            if sleepTimer.isActive {
              Circle()
                .fill(LxTheme.cyan)
                .frame(width: 6, height: 6)
                .offset(x: 8, y: -8)
            }
          }
        }
        .buttonStyle(.plain)

        Button {
          showLyricDetail = true
        } label: {
          Image(systemName: "text.quote")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: 36, height: 36)
            .background(Color.white.opacity(0.08))
            .clipShape(Circle())
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.top, 8)
  }

  private func disc(_ song: MusicInfo, side: CGFloat) -> some View {
    ZStack {
      Circle()
        .stroke(Color.white.opacity(0.07), lineWidth: 1)
        .frame(width: side + 32, height: side + 32)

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

        VinylGrooves()

        Circle()
          .fill(
            RadialGradient(
              colors: [Color.black.opacity(0.15), Color.black.opacity(0.4)],
              center: .center,
              startRadius: side * 0.1,
              endRadius: side * 0.5
            )
          )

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
      .frame(width: side, height: side)
      .clipShape(Circle())
      .shadow(color: Color.black.opacity(0.55), radius: 26, x: 0, y: 14)
      .rotationEffect(.degrees(angle))
    }
    .frame(width: side + 32, height: side + 32)
  }

  private var progressSection: some View {
    let duration = max(player.state.duration, 0)
    let value = isSeeking ? seekTime : player.state.currentTime

    return VStack(spacing: 6) {
      GeometryReader { geometry in
        let fraction = duration > 0 ? min(max(value / duration, 0), 1) : 0
        ZStack(alignment: .leading) {
          Capsule()
            .fill(Color.white.opacity(0.13))
            .frame(height: 3)
          Capsule()
            .fill(LxTheme.gradient)
            .frame(width: geometry.size.width * fraction, height: 3)
          Circle()
            .fill(Color.white)
            .frame(width: 10, height: 10)
            .shadow(color: LxTheme.violet.opacity(0.9), radius: 5)
            .offset(x: geometry.size.width * fraction - 5)
        }
        .frame(height: 20)
        .contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 0)
            .onChanged { gesture in
              guard duration > 0 else { return }
              isSeeking = true
              let ratio = min(max(gesture.location.x / geometry.size.width, 0), 1)
              seekTime = ratio * duration
            }
            .onEnded { gesture in
              guard duration > 0 else { return }
              let ratio = min(max(gesture.location.x / geometry.size.width, 0), 1)
              player.seek(to: ratio * duration)
              isSeeking = false
            }
        )
      }
      .frame(height: 20)

      HStack {
        Text(formatTime(value))
        Spacer()
        Text(formatTime(duration))
      }
      .font(.system(size: 10.5))
      .foregroundColor(LxTheme.dim)
    }
  }

  private var controls: some View {
    HStack {
      Button {
        playback.playMode = playback.playMode.next
      } label: {
        Image(systemName: playback.playMode.symbol)
          .font(.system(size: 18))
          .foregroundColor(LxTheme.dim)
          .frame(width: 44, height: 44)
      }
      .buttonStyle(.plain)

      Spacer()

      Button {
        playback.playPrevious()
      } label: {
        Image(systemName: "backward.fill")
          .font(.system(size: 23))
          .foregroundColor(Color(hex: 0xD5D7E4))
          .frame(width: 44, height: 44)
      }
      .buttonStyle(.plain)

      Button {
        player.toggle()
      } label: {
        ZStack {
          Circle()
            .fill(Color(hex: 0xF4F5F9))
            .frame(width: 62, height: 62)
            .shadow(color: Color.black.opacity(0.5), radius: 18, x: 0, y: 8)
          Image(systemName: player.state.isPlaying ? "pause.fill" : "play.fill")
            .font(.system(size: 24, weight: .bold))
            .foregroundColor(LxTheme.bg)
        }
      }
      .buttonStyle(.plain)

      Button {
        playback.playNext()
      } label: {
        Image(systemName: "forward.fill")
          .font(.system(size: 23))
          .foregroundColor(Color(hex: 0xD5D7E4))
          .frame(width: 44, height: 44)
      }
      .buttonStyle(.plain)

      Spacer()

      Button {
        showQueue = true
      } label: {
        Image(systemName: "list.bullet")
          .font(.system(size: 18))
          .foregroundColor(LxTheme.dim)
          .frame(width: 44, height: 44)
      }
      .buttonStyle(.plain)
    }
    .padding(.top, 8)
  }

  private var currentSong: MusicInfo? {
    playback.current ?? player.current
  }

  private var liked: Bool {
    guard let song = currentSong else { return false }
    return library.isLoved(song)
  }

  private var isDownloading: Bool {
    guard let song = currentSong else { return false }
    return downloads.downloadingIDs.contains(song.id)
  }

  private var actions: some View {
    HStack {
      actionButton(
        icon: liked ? "heart.fill" : "heart",
        title: "喜欢",
        tint: liked ? LxTheme.pink : LxTheme.dim
      ) {
        if let song = playback.current ?? player.current {
          library.toggleLove(song)
        }
      }
      actionButton(icon: "text.bubble", title: "评论") {
        if currentSong?.source == LocalMusicStore.source {
          show(message: "本地歌曲暂无评论")
        } else if onlineSourceService == nil {
          show(message: "在线源暂不可用")
        } else {
          showComments = true
        }
      }
      actionButton(icon: "square.and.arrow.up", title: "分享") {
        showShare = true
      }
      actionButton(
        icon: isDownloading ? "arrow.down.circle.fill" : "arrow.down.circle",
        title: isDownloading ? "下载中" : "下载",
        tint: isDownloading ? LxTheme.cyan : LxTheme.dim
      ) {
        if let song = currentSong {
          downloads.download(song)
        }
      }
    }
    .padding(.top, 12)
    .overlay(
      Rectangle()
        .fill(Color.white.opacity(0.07))
        .frame(height: 1),
      alignment: .top
    )
    .sheet(isPresented: $showShare) {
      if let song = currentSong {
        ShareSheet(items: ["\(song.name) - \(song.singer)"])
      }
    }
  }

  private func actionButton(
    icon: String,
    title: String,
    tint: Color = LxTheme.dim,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      VStack(spacing: 4) {
        Image(systemName: icon)
          .font(.system(size: 19))
        Text(title)
          .font(.system(size: 9.5))
      }
      .foregroundColor(tint)
      .frame(maxWidth: .infinity)
      .padding(.top, 10)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func show(message: String) {
    hintText = message
    showHint = true
  }

  private func formatTime(_ time: Double) -> String {
    guard time.isFinite, time > 0 else { return "00:00" }
    let total = Int(time.rounded())
    return String(format: "%02d:%02d", total / 60, total % 60)
  }
}

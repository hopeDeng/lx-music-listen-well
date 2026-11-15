import SwiftUI

struct NowPlayingView: View {
  @ObservedObject var playback: PlaybackController
  @ObservedObject var player: PlayerEngine
  @Environment(\.dismiss) private var dismiss

  @State private var showLyric = false
  @State private var isSeeking = false
  @State private var seekTime: Double = 0
  @State private var showQueue = false
  @State private var angle: Double = 0

  private let ticker = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
  private let artworkSide: CGFloat = min(UIScreen.main.bounds.width - 88, 320)

  var body: some View {
    ZStack {
      background

      if let song = playback.current ?? player.current {
        content(song)
      } else {
        EmptyStateView(systemImage: "music.note", title: "没有正在播放的歌曲")
          .foregroundColor(.white)
      }
    }
    .onReceive(ticker) { _ in
      guard player.state.isPlaying else { return }
      angle = (angle + 0.6).truncatingRemainder(dividingBy: 360)
    }
    .onChange(of: player.current?.id) { _ in
      angle = 0
    }
    .sheet(isPresented: $showQueue) {
      PlayerQueueSheet(playback: playback)
    }
  }

  private var background: some View {
    ZStack {
      if let url = (playback.current ?? player.current)?.picUrl,
         let parsed = URL(string: url) {
        AsyncImage(url: parsed) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
          } else {
            Color.black
          }
        }
      } else {
        LinearGradient(
          colors: [Color(red: 0.22, green: 0.22, blue: 0.26), .black],
          startPoint: .top,
          endPoint: .bottom
        )
      }
      Color.black.opacity(0.55)
    }
    .ignoresSafeArea()
    .blur(radius: 50)
  }

  private func content(_ song: MusicInfo) -> some View {
    VStack(spacing: 0) {
      topBar(song)

      Spacer(minLength: 12)

      Group {
        if showLyric {
          LyricView(
            lyric: playback.lyric,
            currentTime: player.state.currentTime
          ) { time in
            player.seek(to: time)
          }
        } else {
          artwork(song)
        }
      }
      .frame(height: artworkSide)
      .frame(maxWidth: .infinity)
      .contentShape(Rectangle())
      .onTapGesture {
        withAnimation(.easeInOut(duration: 0.25)) { showLyric.toggle() }
      }
      .gesture(
        DragGesture(minimumDistance: 30).onEnded { value in
          if value.translation.height < -30 {
            withAnimation(.easeInOut(duration: 0.25)) { showLyric = true }
          } else if value.translation.height > 30 {
            withAnimation(.easeInOut(duration: 0.25)) { showLyric = false }
          }
        }
      )

      Spacer(minLength: 12)

      progressSection
      controls
      bottomBar
    }
    .padding(.horizontal, 24)
    .padding(.bottom, 16)
  }

  private func topBar(_ song: MusicInfo) -> some View {
    HStack(spacing: 12) {
      Button {
        dismiss()
      } label: {
        Image(systemName: "chevron.down")
          .font(.system(size: 20, weight: .semibold))
          .frame(width: 32, height: 32)
      }
      .buttonStyle(.plain)

      Spacer(minLength: 0)

      VStack(spacing: 2) {
        Text(song.name)
          .font(.headline)
          .lineLimit(1)
        Text(song.singer)
          .font(.caption)
          .foregroundColor(.white.opacity(0.6))
          .lineLimit(1)
      }

      Spacer(minLength: 0)

      Image(systemName: "ellipsis")
        .font(.system(size: 20))
        .opacity(0.4)
        .frame(width: 32, height: 32)
    }
    .foregroundColor(.white)
    .padding(.top, 8)
  }

  private func artwork(_ song: MusicInfo) -> some View {
    ZStack {
      Circle()
        .fill(Color.black.opacity(0.72))
        .frame(width: artworkSide, height: artworkSide)
      Circle()
        .stroke(Color.white.opacity(0.12), lineWidth: artworkSide * 0.02)
        .frame(width: artworkSide * 0.94, height: artworkSide * 0.94)
      CoverImage(
        url: song.picUrl,
        size: artworkSide * 0.82,
        radius: artworkSide * 0.41
      )
      .rotationEffect(.degrees(angle))
      Circle()
        .fill(Color.black.opacity(0.85))
        .frame(width: artworkSide * 0.1, height: artworkSide * 0.1)
    }
  }

  private var progressSection: some View {
    VStack(spacing: 4) {
      Slider(
        value: Binding(
          get: { isSeeking ? seekTime : player.state.currentTime },
          set: { seekTime = $0 }
        ),
        in: 0...max(player.state.duration, 1),
        onEditingChanged: { editing in
          if editing {
            seekTime = player.state.currentTime
          }
          isSeeking = editing
          if !editing {
            player.seek(to: seekTime)
          }
        }
      )
      .tint(.white)

      HStack {
        Text(formatTime(isSeeking ? seekTime : player.state.currentTime))
        Spacer()
        Text(formatTime(player.state.duration))
      }
      .font(.caption2)
      .foregroundColor(.white.opacity(0.55))
    }
  }

  private var controls: some View {
    HStack(spacing: 40) {
      Button {
        playback.playPrevious()
      } label: {
        Image(systemName: "backward.fill")
          .font(.system(size: 26))
      }
      .buttonStyle(.plain)

      Button {
        player.toggle()
      } label: {
        Image(systemName: player.state.isPlaying ? "pause.circle.fill" : "play.circle.fill")
          .font(.system(size: 72))
      }
      .buttonStyle(.plain)

      Button {
        playback.playNext()
      } label: {
        Image(systemName: "forward.fill")
          .font(.system(size: 26))
      }
      .buttonStyle(.plain)
    }
    .foregroundColor(.white)
    .padding(.top, 16)
  }

  private var bottomBar: some View {
    HStack {
      Button {
        playback.playMode = playback.playMode.next
      } label: {
        Image(systemName: playback.playMode.symbol)
          .font(.system(size: 18))
      }
      .buttonStyle(.plain)

      Spacer()

      Button {
        showQueue = true
      } label: {
        Image(systemName: "list.bullet")
          .font(.system(size: 18))
      }
      .buttonStyle(.plain)
    }
    .foregroundColor(.white.opacity(0.85))
    .padding(.top, 22)
  }

  private func formatTime(_ time: Double) -> String {
    guard time.isFinite, time > 0 else { return "00:00" }
    let total = Int(time.rounded())
    return String(format: "%02d:%02d", total / 60, total % 60)
  }
}

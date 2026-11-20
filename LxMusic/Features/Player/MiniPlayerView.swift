import SwiftUI

struct MiniPlayerView: View {
  @ObservedObject var player: PlayerEngine
  @ObservedObject var playback: PlaybackController
  let onTap: () -> Void
  let onQueue: () -> Void

  private let ticker = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
  @State private var angle: Double = 0

  var body: some View {
    if let current = player.current {
      VStack(spacing: 0) {
        GeometryReader { geometry in
          let fraction = progress
          ZStack(alignment: .leading) {
            LxTheme.fill
            LxTheme.gradient
              .frame(width: geometry.size.width * fraction)
          }
        }
        .frame(height: 2)

        HStack(spacing: 11) {
          miniCover(current)
            .onTapGesture(perform: onTap)

          VStack(alignment: .leading, spacing: 3) {
            Text(current.name)
              .font(.system(size: 13, weight: .medium))
              .foregroundColor(LxTheme.text)
              .lineLimit(1)
            Text(current.singer)
              .font(.system(size: 10.5))
              .foregroundColor(LxTheme.faint)
              .lineLimit(1)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(Rectangle())
          .onTapGesture(perform: onTap)

          Button {
            player.toggle()
          } label: {
            Image(systemName: player.state.isPlaying ? "pause.fill" : "play.fill")
              .font(.system(size: 19))
              .foregroundColor(LxTheme.text)
              .frame(width: 34, height: 34)
          }
          .buttonStyle(.plain)

          Button(action: onQueue) {
            Image("QueueList")
              .renderingMode(.template)
              .resizable()
              .scaledToFit()
              .frame(width: 19, height: 19)
              .foregroundColor(LxTheme.dim)
              .frame(width: 34, height: 34)
          }
          .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
      }
      .background(
        LxTheme.surface2.opacity(0.92)
          .background(.ultraThinMaterial)
      )
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .stroke(LxTheme.line, lineWidth: 1)
      )
      .shadow(color: LxTheme.shadow, radius: 16, x: 0, y: 6)
      .padding(.horizontal, 10)
      .padding(.bottom, 6)
      .onReceive(ticker) { _ in
        guard player.state.isPlaying else { return }
        angle = (angle + 0.6).truncatingRemainder(dividingBy: 360)
      }
    }
  }

  private var progress: Double {
    guard player.state.duration > 0 else { return 0 }
    return min(max(player.state.currentTime / player.state.duration, 0), 1)
  }

  private func miniCover(_ song: MusicInfo) -> some View {
    ZStack {
      if let url = song.picUrl, let parsed = URL(string: url), !url.isEmpty {
        AsyncImage(url: parsed) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
          } else {
            gradientCover(song)
          }
        }
      } else {
        gradientCover(song)
      }
      VinylGrooves()
      Circle()
        .fill(Color(hex: 0x0E0E16))
        .frame(width: 9, height: 9)
        .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 2))
    }
    .frame(width: 42, height: 42)
    .clipShape(Circle())
    .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 2))
    .rotationEffect(.degrees(player.state.isPlaying ? angle : 0))
  }

  private func gradientCover(_ song: MusicInfo) -> some View {
    LxTheme.placeholderGradient(for: song.id)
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
        radius += 4
      }
    }
    .allowsHitTesting(false)
  }
}

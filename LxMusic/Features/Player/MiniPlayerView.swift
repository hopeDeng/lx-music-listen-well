import SwiftUI

struct MiniPlayerView: View {
  @ObservedObject var player: PlayerEngine
  @ObservedObject var playback: PlaybackController
  let onTap: () -> Void

  var body: some View {
    if let current = player.current {
      VStack(spacing: 0) {
        GeometryReader { geometry in
          let fraction = player.state.duration > 0
            ? min(max(player.state.currentTime / player.state.duration, 0), 1)
            : 0
          LxTheme.red
            .frame(width: geometry.size.width * fraction)
        }
        .frame(height: 1.5)

        HStack(spacing: 10) {
          CoverImage(url: current.picUrl, size: 40, radius: 6)

          VStack(alignment: .leading, spacing: 1) {
            Text(current.name)
              .font(.subheadline)
              .fontWeight(.medium)
              .lineLimit(1)
            Text(current.singer)
              .font(.caption)
              .foregroundColor(.secondary)
              .lineLimit(1)
          }

          Spacer(minLength: 8)

          Button {
            player.toggle()
          } label: {
            Image(systemName: player.state.isPlaying ? "pause.fill" : "play.fill")
              .font(.system(size: 20))
              .frame(width: 36, height: 36)
          }
          .buttonStyle(.plain)

          Button {
            playback.playNext()
          } label: {
            Image(systemName: "forward.fill")
              .font(.system(size: 16))
              .frame(width: 32, height: 36)
          }
          .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
      }
      .background(.ultraThinMaterial)
      .contentShape(Rectangle())
      .onTapGesture(perform: onTap)
    }
  }
}

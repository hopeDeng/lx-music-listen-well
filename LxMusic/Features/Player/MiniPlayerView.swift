import SwiftUI

struct MiniPlayerView: View {
  @ObservedObject var player: PlayerEngine

  var body: some View {
    if let current = player.current {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(current.name)
            .font(.subheadline)
            .lineLimit(1)
          Text(current.singer)
            .font(.caption)
            .foregroundColor(.secondary)
            .lineLimit(1)
        }
        Spacer()
        Button {
          player.toggle()
        } label: {
          Image(systemName: player.state.isPlaying ? "pause.fill" : "play.fill")
            .font(.title3)
        }
      }
      .padding(.horizontal)
      .padding(.vertical, 10)
      .background(.ultraThinMaterial)
    }
  }
}

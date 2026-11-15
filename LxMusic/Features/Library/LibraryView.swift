import SwiftUI

struct LibraryView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController
  private let songs: [MusicInfo]

  init(container: AppContainer, playback: PlaybackController) {
    self.container = container
    self.playback = playback
    self.songs = container.loadSongs()
  }

  var body: some View {
    List(songs) { song in
      Button {
        let index = songs.firstIndex(of: song) ?? 0
        playback.play(queue: songs, startingAt: index)
      } label: {
        HStack {
          VStack(alignment: .leading, spacing: 4) {
            Text(song.name)
              .foregroundColor(.primary)
            Text(song.singer)
              .font(.caption)
              .foregroundColor(.secondary)
          }
          Spacer()
          if playback.loadingSongID == song.id {
            ProgressView()
          }
        }
      }
    }
    .alert("出错了", isPresented: Binding(
      get: { playback.errorMessage != nil },
      set: { if !$0 { playback.errorMessage = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(playback.errorMessage ?? "")
    }
  }
}

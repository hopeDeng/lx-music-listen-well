import SwiftUI

struct SongListDetailView: View {
  @ObservedObject var playback: PlaybackController
  private let service: OnlineSongListProviding
  private let source: String
  private let id: String
  private let title: String

  init(
    service: OnlineSongListProviding,
    source: String,
    id: String,
    title: String,
    playback: PlaybackController
  ) {
    self.service = service
    self.source = source
    self.id = id
    self.title = title
    self.playback = playback
  }

  var body: some View {
    ProgressView()
      .navigationTitle(title)
  }
}

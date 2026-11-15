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
    ScrollView {
      LazyVStack(spacing: 0) {
        HStack {
          Text("本地音乐")
            .font(.headline)
          Spacer()
          Text("\(songs.count) 首")
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(.top, 12)
        .padding(.bottom, 4)

        ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
          Button {
            playback.play(queue: songs, startingAt: index)
          } label: {
            row(song)
          }
          .buttonStyle(.plain)
          Divider().padding(.leading, 76)
        }

        if songs.isEmpty {
          EmptyStateView(
            systemImage: "music.note.house",
            title: "还没有本地歌曲",
            message: "导入音乐功能即将上线"
          )
        }
      }
      .padding(.horizontal, LxTheme.pagePadding)
      .padding(.bottom, 16)
    }
    .background(LxTheme.groupedBackground.ignoresSafeArea())
    .navigationTitle("音乐库")
    .navigationBarTitleDisplayMode(.inline)
    .alert("出错了", isPresented: Binding(
      get: { playback.errorMessage != nil },
      set: { if !$0 { playback.errorMessage = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(playback.errorMessage ?? "")
    }
  }

  private func row(_ song: MusicInfo) -> some View {
    let isCurrent = playback.current?.id == song.id
    return HStack(spacing: 12) {
      CoverImage(url: song.picUrl, size: 48, radius: 6)
      VStack(alignment: .leading, spacing: 3) {
        Text(song.name)
          .font(.system(size: 15, weight: isCurrent ? .semibold : .regular))
          .foregroundColor(isCurrent ? LxTheme.red : .primary)
          .lineLimit(1)
        Text(song.singer)
          .font(.system(size: 12))
          .foregroundColor(.secondary)
          .lineLimit(1)
      }
      Spacer(minLength: 0)
      if playback.loadingSongID == song.id {
        ProgressView()
      }
    }
    .padding(.vertical, 6)
    .contentShape(Rectangle())
  }
}

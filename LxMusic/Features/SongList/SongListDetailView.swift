import SwiftUI

struct SongListDetailView: View {
  @ObservedObject var playback: PlaybackController
  @StateObject private var viewModel: SongListDetailViewModel
  private let title: String

  init(
    service: OnlineSongListProviding,
    source: String,
    id: String,
    title: String,
    playback: PlaybackController
  ) {
    self.title = title
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: SongListDetailViewModel(service: service, source: source, id: id)
    )
  }

  var body: some View {
    List {
      Section {
        Button {
          playback.play(
            queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
            startingAt: 0
          )
        } label: {
          Label("播放全部", systemImage: "play.fill")
        }
        .disabled(viewModel.songs.isEmpty)
      }

      Section("歌曲 \(viewModel.songs.count)") {
        ForEach(Array(viewModel.songs.enumerated()), id: \.offset) { index, song in
          Button {
            playback.play(
              queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
              startingAt: index
            )
          } label: {
            SongRow(
              title: song.name,
              subtitle: song.singer,
              source: song.source,
              isLoading: playback.loadingSongID == song.id
            )
          }
        }
        if !viewModel.isLoading, viewModel.songs.isEmpty {
          Text("暂无歌曲")
            .foregroundColor(.secondary)
        }
        if viewModel.page < viewModel.allPage {
          Button {
            Task { await viewModel.loadMore() }
          } label: {
            if viewModel.isLoadingMore {
              ProgressView()
            } else {
              Text("加载更多")
            }
          }
        }
      }

      if viewModel.isLoading {
        Section {
          HStack {
            Spacer()
            ProgressView()
            Spacer()
          }
        }
      }
    }
    .navigationTitle(title)
    .task {
      if viewModel.songs.isEmpty { await viewModel.load() }
    }
    .alert("出错了", isPresented: Binding(
      get: { viewModel.errorMessage != nil },
      set: { if !$0 { viewModel.errorMessage = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
  }
}

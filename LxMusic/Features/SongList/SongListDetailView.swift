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
    ScrollView {
      LazyVStack(spacing: 0) {
        header

        PrimaryButton(title: "播放全部") {
          play(at: 0)
        }
        .disabled(viewModel.songs.isEmpty)
        .padding(.horizontal, LxTheme.pagePadding)
        .padding(.top, 14)
        .padding(.bottom, 8)

        ForEach(Array(viewModel.songs.enumerated()), id: \.offset) { index, song in
          Button {
            play(at: index)
          } label: {
            SongRowView(
              song: song,
              index: index + 1,
              isCurrent: playback.current?.id == song.id,
              isLoading: playback.loadingSongID == song.id
            )
            .padding(.horizontal, LxTheme.pagePadding)
          }
          .buttonStyle(.plain)
          Divider().padding(.leading, 84)
        }

        if viewModel.isLoading {
          LoadingRow()
        } else if !viewModel.songs.isEmpty && viewModel.page < viewModel.allPage {
          Button {
            Task { await viewModel.loadMore() }
          } label: {
            Text("加载更多")
              .font(.subheadline)
              .foregroundColor(.secondary)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 14)
          }
          .buttonStyle(.plain)
        }

        if !viewModel.isLoading, viewModel.songs.isEmpty {
          EmptyStateView(systemImage: "music.note.list", title: "暂无歌曲")
        }
      }
      .padding(.bottom, 16)
    }
    .background(LxTheme.groupedBackground.ignoresSafeArea())
    .navigationTitle("")
    .navigationBarTitleDisplayMode(.inline)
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

  private var header: some View {
    HStack(alignment: .bottom, spacing: 14) {
      CoverImage(url: viewModel.songs.first?.picUrl, size: 108, radius: 10)
      VStack(alignment: .leading, spacing: 6) {
        Text(title)
          .font(.title3)
          .fontWeight(.bold)
          .lineLimit(2)
        Text("\(viewModel.songs.count) 首歌曲")
          .font(.caption)
          .foregroundColor(.secondary)
      }
      Spacer(minLength: 0)
    }
    .padding(LxTheme.pagePadding)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      LinearGradient(
        colors: [LxTheme.red.opacity(0.26), LxTheme.groupedBackground],
        startPoint: .top,
        endPoint: .bottom
      )
    )
  }

  private func play(at index: Int) {
    guard !viewModel.songs.isEmpty else { return }
    playback.play(
      queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
      startingAt: index
    )
  }
}

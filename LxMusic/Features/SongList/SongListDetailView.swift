import SwiftUI

struct SongListDetailView: View {
  @ObservedObject var playback: PlaybackController
  @EnvironmentObject private var favorites: FavoriteSongListStore
  @StateObject private var viewModel: SongListDetailViewModel
  private let title: String
  private let cover: String?

  init(
    service: OnlineSongListProviding,
    source: String,
    id: String,
    title: String,
    cover: String? = nil,
    playback: PlaybackController
  ) {
    self.title = title
    self.cover = cover
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: SongListDetailViewModel(service: service, source: source, id: id)
    )
  }

  var body: some View {
    ScrollView(showsIndicators: false) {
      LazyVStack(spacing: 0) {
        DetailHeaderView(
          title: displayTitle,
          subtitle: displaySubtitle,
          songCount: songCount,
          coverURL: displayCover,
          coverSeed: displayTitle,
          isFavorite: isFavorite,
          onToggleFavorite: toggleFavorite,
          onPlayAll: playAll
        )

        ForEach(Array(viewModel.songs.enumerated()), id: \.offset) { index, song in
          Button {
            playback.playSingle(MusicInfo(onlineSong: song))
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
          .songContextMenu(song: song, playback: playback)

          if index < viewModel.songs.count - 1 {
            Divider().background(LxTheme.line).padding(.leading, LxTheme.pagePadding + 58)
          }
        }

        if viewModel.isLoading {
          LoadingRow()
        } else if !viewModel.songs.isEmpty && viewModel.page < viewModel.allPage {
          Button {
            Task { await viewModel.loadMore() }
          } label: {
            Text("加载更多")
              .font(.system(size: 13))
              .foregroundColor(LxTheme.dim)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 16)
          }
          .buttonStyle(.plain)
        }

        if !viewModel.isLoading, viewModel.songs.isEmpty {
          EmptyStateView(systemImage: "music.note.list", title: "暂无歌曲")
        }
      }
      .padding(.bottom, 20)
    }
    .background(LxTheme.glow.ignoresSafeArea())
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarHidden(false)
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

  private var displayCover: String? {
    viewModel.info?.img ?? cover ?? viewModel.songs.first?.picUrl
  }

  private var displayTitle: String {
    viewModel.info?.name ?? title
  }

  private var displaySubtitle: String {
    guard let desc = viewModel.info?.desc, !desc.isEmpty else {
      return "精选歌单 · 每日更新"
    }
    return desc
  }

  private var songCount: Int {
    viewModel.total > 0 ? viewModel.total : viewModel.songs.count
  }

  private var isFavorite: Bool {
    favorites.contains(source: viewModel.source, listID: viewModel.id, kind: .songList)
  }

  private func toggleFavorite() {
    favorites.toggle(
      source: viewModel.source,
      listID: viewModel.id,
      name: displayTitle,
      cover: displayCover,
      subtitle: displaySubtitle,
      kind: .songList
    )
  }

  private func playAll() {
    guard !viewModel.songs.isEmpty else { return }
    playback.play(
      queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
      startingAt: 0
    )
  }
}

import SwiftUI

struct BoardDetailView: View {
  @ObservedObject var playback: PlaybackController
  @EnvironmentObject private var favorites: FavoriteSongListStore
  @StateObject private var viewModel: BoardDetailViewModel
  private let title: String

  init(
    service: OnlineBoardProviding,
    source: String,
    bangid: String,
    title: String,
    playback: PlaybackController
  ) {
    self.title = title
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: BoardDetailViewModel(service: service, source: source, bangid: bangid)
    )
  }

  var body: some View {
    ScrollView(showsIndicators: false) {
      LazyVStack(spacing: 0) {
        DetailHeaderView(
          title: title,
          subtitle: boardSubtitle,
          songCount: viewModel.songs.count,
          coverURL: viewModel.songs.first?.picUrl,
          coverSeed: title,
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
          EmptyStateView(systemImage: "chart.bar", title: "暂无歌曲")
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

  private var boardSubtitle: String {
    "实时更新 · 精选榜单"
  }

  private var isFavorite: Bool {
    favorites.contains(source: viewModel.source, listID: viewModel.bangid, kind: .board)
  }

  private func toggleFavorite() {
    favorites.toggle(
      source: viewModel.source,
      listID: viewModel.bangid,
      name: title,
      cover: viewModel.songs.first?.picUrl,
      subtitle: boardSubtitle,
      kind: .board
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

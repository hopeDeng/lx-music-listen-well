import SwiftUI

struct SongListCategoryView: View {
  @ObservedObject var playback: PlaybackController
  @StateObject private var viewModel: SongListCategoryViewModel

  init(service: OnlineSongListProviding, source: String, playback: PlaybackController) {
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: SongListCategoryViewModel(service: service, source: source)
    )
  }

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(alignment: .leading, spacing: 16) {
        tagChips

        LazyVGrid(
          columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
          alignment: .leading,
          spacing: 18
        ) {
          ForEach(viewModel.lists) { list in
            NavigationLink {
              SongListDetailView(
                service: viewModel.service,
                source: list.source,
                id: list.id,
                title: list.name,
                cover: list.img,
                playback: playback
              )
            } label: {
              SongListCard(list: list)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, LxTheme.pagePadding)

        if viewModel.isLoading || viewModel.isLoadingMore {
          LoadingRow()
        } else if viewModel.page < viewModel.allPage {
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

        if !viewModel.isLoading, viewModel.lists.isEmpty {
          EmptyStateView(systemImage: "square.stack", title: "暂无歌单")
        }
      }
      .padding(.vertical, 10)
    }
    .background(LxTheme.glow.ignoresSafeArea())
    .navigationTitle("歌单广场")
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarHidden(false)
    .task {
      if viewModel.tags.isEmpty { await viewModel.load() }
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

  private var tagChips: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(viewModel.tags) { tag in
          Button {
            Task { await viewModel.selectTag(tag) }
          } label: {
            Chip(
              title: tag.name,
              selected: tag.id == viewModel.selectedTagId
            )
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, LxTheme.pagePadding)
    }
  }
}

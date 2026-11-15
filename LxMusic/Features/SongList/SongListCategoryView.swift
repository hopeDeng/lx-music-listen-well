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
    List {
      if !viewModel.tags.isEmpty {
        Section {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
              ForEach(viewModel.tags) { tag in
                Button {
                  Task { await viewModel.selectTag(tag) }
                } label: {
                  Text(tag.name)
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                      tag.id == viewModel.selectedTagId
                        ? Color.accentColor.opacity(0.2)
                        : Color.secondary.opacity(0.12)
                    )
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
              }
            }
            .padding(.vertical, 4)
          }
        }
      }

      Section("歌单") {
        ForEach(viewModel.lists) { list in
          NavigationLink {
            SongListDetailView(
              service: viewModel.service,
              source: list.source,
              id: list.id,
              title: list.name,
              playback: playback
            )
          } label: {
            SongListRow(list: list)
          }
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
    .navigationTitle("歌单分类")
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
}

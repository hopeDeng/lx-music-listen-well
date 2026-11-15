import SwiftUI

struct SearchView: View {
  @ObservedObject var viewModel: SearchViewModel
  @ObservedObject var playback: PlaybackController
  let songListService: OnlineSongListProviding

  var body: some View {
    List {
      Section {
        TextField("搜索歌曲、歌手、歌单", text: $viewModel.keyword)
          .textInputAutocapitalization(.never)
          .submitLabel(.search)
          .onChange(of: viewModel.keyword) { _ in
            viewModel.requestSuggestions()
          }
          .onSubmit {
            Task { await viewModel.search() }
          }
        HStack {
          Picker("平台", selection: $viewModel.source) {
            ForEach(SearchViewModel.platforms) { platform in
              Text(platform.name).tag(platform.id)
            }
          }
          .pickerStyle(.menu)
          Spacer()
          Picker("类型", selection: $viewModel.mode) {
            ForEach(SearchViewModel.Mode.allCases) { mode in
              Text(mode.rawValue).tag(mode)
            }
          }
          .pickerStyle(.segmented)
          .frame(width: 140)
        }
      }

      if !viewModel.suggestions.isEmpty {
        Section("联想") {
          ForEach(viewModel.suggestions, id: \.self) { item in
            Button(item) {
              Task { await viewModel.selectKeyword(item) }
            }
          }
        }
      }

      if !viewModel.didSearch {
        if !viewModel.history.isEmpty {
          Section {
            ForEach(viewModel.history, id: \.self) { item in
              Button(item) {
                Task { await viewModel.selectKeyword(item) }
              }
            }
            Button("清空历史", role: .destructive) {
              viewModel.clearHistory()
            }
          } header: {
            Text("搜索历史")
          }
        }
        if !viewModel.hotKeywords.isEmpty {
          Section("热搜") {
            ForEach(viewModel.hotKeywords, id: \.self) { item in
              Button(item) {
                Task { await viewModel.selectKeyword(item) }
              }
            }
          }
        }
      }

      if viewModel.mode == .song {
        Section {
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
          if viewModel.didSearch,
             !viewModel.isLoading,
             viewModel.songs.isEmpty {
            Text("没有找到相关歌曲")
              .foregroundColor(.secondary)
          }
          if viewModel.source != "all" && viewModel.page < viewModel.allPage {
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
        } header: {
          if viewModel.didSearch {
            Text("歌曲 \(viewModel.songs.count)")
          }
        }
      } else {
        Section {
          NavigationLink("分类浏览") {
            SongListCategoryView(
              service: songListService,
              source: viewModel.source == "all" ? "kw" : viewModel.source,
              playback: playback
            )
          }
          ForEach(viewModel.songLists) { list in
            NavigationLink {
              SongListDetailView(
                service: songListService,
                source: list.source,
                id: list.id,
                title: list.name,
                playback: playback
              )
            } label: {
              SongListRow(list: list)
            }
          }
          if viewModel.didSearch,
             !viewModel.isLoading,
             viewModel.songLists.isEmpty {
            Text("没有找到相关歌单")
              .foregroundColor(.secondary)
          }
        } header: {
          Text("歌单")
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
    .navigationTitle("搜索")
    .task {
      await viewModel.loadInitial()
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

struct SongRow: View {
  let title: String
  let subtitle: String
  let source: String
  let isLoading: Bool

  var body: some View {
    HStack {
      VStack(alignment: .leading, spacing: 4) {
        Text(title).foregroundColor(.primary)
        Text("\(subtitle) · \(sourceLabel)")
          .font(.caption)
          .foregroundColor(.secondary)
      }
      Spacer()
      if isLoading { ProgressView() }
    }
  }

  private var sourceLabel: String {
    SearchViewModel.platforms.first { $0.id == source }?.name ?? source
  }
}

struct SongListRow: View {
  let list: OnlineSongList

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(list.name)
      HStack(spacing: 8) {
        if let author = list.author { Text(author) }
        if let count = list.total { Text("\(count) 首") }
        if let playCount = list.playCount { Text(playCount) }
      }
      .font(.caption)
      .foregroundColor(.secondary)
    }
  }
}

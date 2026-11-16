import SwiftUI

struct SearchView: View {
  @ObservedObject var viewModel: SearchViewModel
  @ObservedObject var playback: PlaybackController
  let songListService: OnlineSongListProviding

  @FocusState private var isSearchFocused: Bool

  var body: some View {
    VStack(spacing: 0) {
      searchBar
        .padding(.horizontal, LxTheme.pagePadding)
        .padding(.top, 8)
      platformChips
        .padding(.vertical, 10)

      if viewModel.didSearch && viewModel.suggestions.isEmpty {
        modePicker
          .padding(.horizontal, LxTheme.pagePadding)
          .padding(.bottom, 8)
      }

      content
    }
    .background(LxTheme.groupedBackground.ignoresSafeArea())
    .navigationBarHidden(true)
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

  private var searchBar: some View {
    HStack(spacing: 10) {
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 14))
          .foregroundColor(.secondary)
        TextField("搜索歌曲、歌手、歌单", text: $viewModel.keyword)
          .font(.system(size: 15))
          .textInputAutocapitalization(.never)
          .submitLabel(.search)
          .focused($isSearchFocused)
          .onChange(of: viewModel.keyword) { _ in
            viewModel.requestSuggestions()
          }
          .onSubmit {
            isSearchFocused = false
            Task { await viewModel.search() }
          }
        if !viewModel.keyword.isEmpty {
          Button {
            viewModel.keyword = ""
            viewModel.requestSuggestions()
          } label: {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 14))
              .foregroundColor(.secondary)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 9)
      .background(LxTheme.secondaryBackground)
      .clipShape(Capsule())

      if isSearchFocused || !viewModel.keyword.isEmpty {
        Button("取消") {
          isSearchFocused = false
          viewModel.reset()
        }
        .font(.system(size: 15))
        .foregroundColor(.primary)
      }
    }
  }

  private var platformChips: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(SearchViewModel.platforms) { platform in
          Button {
            Task { await viewModel.selectSource(platform.id) }
          } label: {
            Chip(
              title: platform.name,
              selected: viewModel.source == platform.id
            )
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, LxTheme.pagePadding)
    }
  }

  private var modePicker: some View {
    HStack(spacing: 24) {
      ForEach(SearchViewModel.Mode.allCases) { mode in
        Button {
          Task { await viewModel.selectMode(mode) }
        } label: {
          VStack(spacing: 4) {
            Text(mode.rawValue)
              .font(.system(size: 15, weight: viewModel.mode == mode ? .semibold : .regular))
              .foregroundColor(viewModel.mode == mode ? .primary : .secondary)
            Capsule()
              .fill(viewModel.mode == mode ? LxTheme.red : .clear)
              .frame(width: 20, height: 2)
          }
        }
        .buttonStyle(.plain)
      }
      Spacer()
    }
  }

  @ViewBuilder
  private var content: some View {
    if !viewModel.suggestions.isEmpty {
      suggestionList
    } else if viewModel.didSearch {
      resultsView
    } else {
      discoverView
    }
  }

  private var suggestionList: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(viewModel.suggestions, id: \.self) { item in
          Button {
            isSearchFocused = false
            Task { await viewModel.selectKeyword(item) }
          } label: {
            HStack(spacing: 10) {
              Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
              Text(item)
                .font(.system(size: 15))
                .foregroundColor(.primary)
              Spacer()
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          Divider()
        }
      }
      .padding(.horizontal, LxTheme.pagePadding)
    }
  }

  private var discoverView: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 26) {
        if !viewModel.history.isEmpty {
          VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "搜索历史", actionTitle: "清空") {
              viewModel.clearHistory()
            }
            LazyVGrid(
              columns: [GridItem(.adaptive(minimum: 88), spacing: 8, alignment: .leading)],
              alignment: .leading,
              spacing: 8
            ) {
              ForEach(viewModel.history, id: \.self) { item in
                Button {
                  Task { await viewModel.selectKeyword(item) }
                } label: {
                  Chip(title: item)
                }
                .buttonStyle(.plain)
              }
            }
          }
        }

        if !viewModel.hotKeywords.isEmpty {
          VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "热搜")
            ForEach(Array(viewModel.hotKeywords.prefix(20).enumerated()), id: \.offset) { index, item in
              Button {
                Task { await viewModel.selectKeyword(item) }
              } label: {
                HStack(spacing: 12) {
                  Text("\(index + 1)")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(index < 3 ? LxTheme.red : .secondary)
                    .frame(width: 22, alignment: .leading)
                  Text(item)
                    .font(.system(size: 15))
                    .foregroundColor(.primary)
                  Spacer()
                }
                .padding(.vertical, 7)
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
            }
          }
        }

        if viewModel.history.isEmpty && viewModel.hotKeywords.isEmpty {
          EmptyStateView(
            systemImage: "magnifyingglass",
            title: "搜索歌曲、歌手或歌单",
            message: "支持酷我、酷狗、QQ、网易、咪咕"
          )
        }
      }
      .padding(LxTheme.pagePadding)
    }
  }

  private var resultsView: some View {
    ScrollView {
      LazyVStack(spacing: 0) {
        if viewModel.mode == .song {
          songResults
        } else {
          songListResults
        }

        if viewModel.isLoading {
          LoadingRow()
        }
      }
      .padding(.horizontal, LxTheme.pagePadding)
      .padding(.bottom, 16)
    }
  }

  @ViewBuilder
  private var songResults: some View {
    ForEach(Array(viewModel.songs.enumerated()), id: \.offset) { index, song in
      Button {
        play(viewModel.songs, at: index)
      } label: {
        SongRowView(
          song: song,
          index: index + 1,
          isCurrent: playback.current?.id == song.id,
          isLoading: playback.loadingSongID == song.id
        )
      }
      .buttonStyle(.plain)
      Divider().padding(.leading, 84)
    }

    if viewModel.didSearch, !viewModel.isLoading, viewModel.songs.isEmpty {
      EmptyStateView(systemImage: "music.note.list", title: "没有找到相关歌曲")
    }

    if viewModel.source != "all" && viewModel.page < viewModel.allPage {
      Button {
        Task { await viewModel.loadMore() }
      } label: {
        HStack {
          Spacer()
          if viewModel.isLoadingMore {
            ProgressView()
          } else {
            Text("加载更多")
              .font(.subheadline)
              .foregroundColor(.secondary)
          }
          Spacer()
        }
        .padding(.vertical, 14)
      }
      .buttonStyle(.plain)
    }
  }

  @ViewBuilder
  private var songListResults: some View {
    NavigationLink {
      SongListCategoryView(
        service: songListService,
        source: viewModel.source == "all" ? "kw" : viewModel.source,
        playback: playback
      )
    } label: {
      HStack(spacing: 10) {
        Image(systemName: "square.grid.2x2")
          .foregroundColor(LxTheme.red)
        Text("分类浏览")
          .font(.system(size: 15))
          .foregroundColor(.primary)
        Spacer()
        Image(systemName: "chevron.right")
          .font(.system(size: 12))
          .foregroundColor(.secondary)
      }
      .padding(.vertical, 12)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)

    Divider()

    LazyVGrid(
      columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
      alignment: .leading,
      spacing: 18
    ) {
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
          SongListCard(list: list)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.top, 12)

    if viewModel.didSearch, !viewModel.isLoading, viewModel.songLists.isEmpty {
      EmptyStateView(systemImage: "square.stack", title: "没有找到相关歌单")
    }
  }

  private func play(_ songs: [OnlineSong], at index: Int) {
    playback.play(
      queue: songs.map(MusicInfo.init(onlineSong:)),
      startingAt: index
    )
  }
}

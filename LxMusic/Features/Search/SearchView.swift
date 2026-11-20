import SwiftUI

struct SearchView: View {
  @ObservedObject var viewModel: SearchViewModel
  @ObservedObject var playback: PlaybackController
  let songListService: OnlineSongListProviding

  @Environment(\.presentationMode) private var presentationMode
  @FocusState private var isSearchFocused: Bool

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        NavBackButton()
        searchBar
      }
      .padding(.horizontal, LxTheme.pagePadding)
      .padding(.top, 8)
      .padding(.bottom, 10)

      platformChips
        .padding(.bottom, 8)

      if viewModel.didSearch && viewModel.suggestions.isEmpty {
        modePicker
          .padding(.horizontal, LxTheme.pagePadding)
          .padding(.bottom, 8)
      }

      content
    }
    .background(LxTheme.glow.ignoresSafeArea())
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
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 14, weight: .medium))
          .foregroundColor(LxTheme.faint)

        ZStack(alignment: .leading) {
          if viewModel.keyword.isEmpty {
            Text("搜索歌曲、歌手、歌单")
              .font(.system(size: 15))
              .foregroundColor(LxTheme.faint)
          }
          TextField("", text: $viewModel.keyword)
            .font(.system(size: 15))
            .foregroundColor(LxTheme.text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .focused($isSearchFocused)
            .onChange(of: viewModel.keyword) { _ in
              viewModel.requestSuggestions()
            }
            .onSubmit {
              isSearchFocused = false
              Task { await viewModel.search() }
            }
        }

        if !viewModel.keyword.isEmpty {
          Button {
            viewModel.keyword = ""
            viewModel.requestSuggestions()
          } label: {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 14))
              .foregroundColor(LxTheme.faint)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 11)
      .background(Color.white.opacity(0.06))
      .clipShape(Capsule())
      .overlay(Capsule().stroke(LxTheme.line, lineWidth: 1))

      if isSearchFocused || !viewModel.keyword.isEmpty {
        Button("取消") {
          isSearchFocused = false
          viewModel.reset()
          presentationMode.wrappedValue.dismiss()
        }
        .font(.system(size: 14))
        .foregroundColor(LxTheme.dim)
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
          VStack(spacing: 5) {
            Text(mode.rawValue)
              .font(.system(size: 14, weight: viewModel.mode == mode ? .semibold : .regular))
              .foregroundColor(viewModel.mode == mode ? LxTheme.text : LxTheme.faint)
            Capsule()
              .fill(viewModel.mode == mode ? AnyShapeStyle(LxTheme.gradient) : AnyShapeStyle(Color.clear))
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
                .foregroundColor(LxTheme.faint)
              Text(item)
                .font(.system(size: 14.5))
                .foregroundColor(LxTheme.text)
              Spacer()
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          Divider().background(LxTheme.line)
        }
      }
      .padding(.horizontal, LxTheme.pagePadding)
    }
  }

  private var discoverView: some View {
    ScrollView(showsIndicators: false) {
      VStack(alignment: .leading, spacing: 22) {
        if viewModel.mode == .songList {
          songListPlazaCard
        }

        if !viewModel.history.isEmpty {
          VStack(alignment: .leading, spacing: 10) {
            HStack {
              Text("搜索历史")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(LxTheme.text)
              Spacer()
              Button("清空") { viewModel.clearHistory() }
                .font(.system(size: 12))
                .foregroundColor(LxTheme.faint)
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
          VStack(alignment: .leading, spacing: 4) {
            Text("热搜")
              .font(.system(size: 15, weight: .semibold))
              .foregroundColor(LxTheme.text)
              .padding(.bottom, 4)
            ForEach(Array(viewModel.hotKeywords.prefix(20).enumerated()), id: \.offset) { index, item in
              Button {
                Task { await viewModel.selectKeyword(item) }
              } label: {
                HStack(spacing: 12) {
                  Text("\(index + 1)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(rankColor(index))
                    .frame(width: 22, alignment: .leading)
                  Text(item)
                    .font(.system(size: 14))
                    .foregroundColor(LxTheme.text)
                    .lineLimit(1)
                  Spacer()
                  Image(systemName: "arrow.up.right")
                    .font(.system(size: 11))
                    .foregroundColor(LxTheme.faint)
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
            }
          }
        }

        if viewModel.history.isEmpty && viewModel.hotKeywords.isEmpty && viewModel.mode != .songList {
          EmptyStateView(
            systemImage: "magnifyingglass",
            title: "搜索歌曲、歌手或歌单",
            message: "支持酷我、酷狗、QQ、网易、咪咕"
          )
        }
      }
      .padding(.horizontal, LxTheme.pagePadding)
      .padding(.bottom, 24)
    }
  }

  private var songListPlazaCard: some View {
    NavigationLink {
      SongListCategoryView(
        service: songListService,
        source: viewModel.source == "all" ? "kw" : viewModel.source,
        playback: playback
      )
    } label: {
      HStack(spacing: 13) {
        Image(systemName: "square.grid.2x2.fill")
          .font(.system(size: 20, weight: .semibold))
          .foregroundColor(.white)
          .frame(width: 46, height: 46)
          .background(
            LinearGradient(
              colors: [Color(hex: 0x10B981), LxTheme.cyan],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
          .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        VStack(alignment: .leading, spacing: 4) {
          Text("歌单广场")
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(LxTheme.text)
          Text("按分类浏览热门歌单")
            .font(.system(size: 11.5))
            .foregroundColor(LxTheme.faint)
        }
        Spacer()
        Image(systemName: "chevron.right")
          .font(.system(size: 12, weight: .semibold))
          .foregroundColor(LxTheme.faint)
      }
      .lxCard()
    }
    .buttonStyle(.plain)
  }

  private var resultsView: some View {
    ScrollView(showsIndicators: false) {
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
        playback.playSingle(MusicInfo(onlineSong: song))
      } label: {
        SongRowView(
          song: song,
          index: index + 1,
          isCurrent: playback.current?.id == song.id,
          isLoading: playback.loadingSongID == song.id
        )
      }
      .buttonStyle(.plain)
      .songContextMenu(song: song, playback: playback)

      if index < viewModel.songs.count - 1 {
        Divider().background(LxTheme.line).padding(.leading, 58)
      }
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
            ProgressView().tint(LxTheme.dim)
          } else {
            Text("加载更多")
              .font(.system(size: 13))
              .foregroundColor(LxTheme.dim)
          }
          Spacer()
        }
        .padding(.vertical, 16)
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
          .foregroundColor(LxTheme.cyan)
        Text("分类浏览")
          .font(.system(size: 14.5))
          .foregroundColor(LxTheme.text)
        Spacer()
        Image(systemName: "chevron.right")
          .font(.system(size: 12))
          .foregroundColor(LxTheme.faint)
      }
      .padding(.vertical, 14)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)

    Divider().background(LxTheme.line)

    LazyVGrid(
      columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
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
            cover: list.img,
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

  private func rankColor(_ index: Int) -> Color {
    switch index {
    case 0: return LxTheme.pink
    case 1: return LxTheme.orange
    case 2: return LxTheme.cyan
    default: return LxTheme.faint
    }
  }
}

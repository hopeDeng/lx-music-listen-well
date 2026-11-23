import SwiftUI

/// 搜索页，复刻 Android `screens/Home/Views/Search`：
/// - HeaderBar：左音源文字按钮（Menu 下拉，源名受 common.sourceNameType alias/real）
///   + 右搜索输入框（放大镜 + clear + placeholder），底部分隔线 c-border-background
/// - 类型 tab「歌曲/歌单」：激活 c-primary-font-active + 下划线 c-primary-background-active
/// - 联想浮层 TipSearchOverlay（debounce 500ms，失焦/提交隐藏）
/// - 空态 SearchBlankView（热搜/历史胶囊）
/// - 结果：单曲 → OnlineListView（all 聚合 showSource=true，分页）；
///   歌单 → 自适应网格卡片（正方形封面圆角 4 + 右上源标签 + 名字 12 号 2 行），点击进详情。
struct SearchView: View {
  @ObservedObject var viewModel: SearchViewModel
  @ObservedObject var playback: PlaybackController
  let songListService: OnlineSongListProviding

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings

  @FocusState private var isSearchFocused: Bool
  @State private var isMultiSelect = false

  private var trimmedKeyword: String {
    viewModel.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  var body: some View {
    VStack(spacing: 0) {
      headerBar
      typeSelector
      content
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .task {
      await viewModel.loadInitial()
    }
    .onChange(of: viewModel.source) { _ in isMultiSelect = false }
    .onChange(of: viewModel.mode) { _ in isMultiSelect = false }
    .alert("出错了", isPresented: Binding(
      get: { viewModel.errorMessage != nil },
      set: { if !$0 { viewModel.errorMessage = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
  }

  // MARK: - 顶栏（对照 Search/HeaderBar：高 38 + 底部分隔线）

  private var headerBar: some View {
    HStack(spacing: 0) {
      sourceSelector
      searchInput
    }
    .frame(height: 38)
    .padding(.trailing, 10)
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  /// 音源选择器（对照 components/SourceSelector：文字按钮 + 下拉菜单）
  private var sourceSelector: some View {
    Menu {
      ForEach(viewModel.availableSources, id: \.self) { id in
        Button {
          Task { await viewModel.selectSource(id) }
        } label: {
          if id == viewModel.source {
            Label(sourceName(id), systemImage: "checkmark")
          } else {
            Text(sourceName(id))
          }
        }
      }
    } label: {
      Text(sourceName(viewModel.source))
        .font(.system(size: 15))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(1)
        .padding(.horizontal, 15)
        .frame(height: 38)
        .contentShape(Rectangle())
    }
  }

  /// 搜索输入框（对照 HeaderBar/SearchInput + common/Input：高 32 字号 14 + clear）
  private var searchInput: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font-label"))

      ZStack(alignment: .leading) {
        if viewModel.keyword.isEmpty {
          Text("Search for something...")
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-primary-dark-100-alpha-600", fallback: themeManager.color("c-font-label")))
        }
        TextField("", text: $viewModel.keyword)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .submitLabel(.search)
          .focused($isSearchFocused)
          .onChange(of: viewModel.keyword) { _ in
            viewModel.requestSuggestions()
          }
          .onSubmit { submitSearch() }
      }

      if !viewModel.keyword.isEmpty {
        Button {
          viewModel.keyword = ""
          viewModel.hideSuggestions()
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font-label"))
            .padding(.horizontal, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .frame(height: 32)
  }

  // MARK: - 类型 tab（对照 SearchTypeSelector：激活文字 + 底部下划线）

  private var typeSelector: some View {
    HStack(spacing: 0) {
      ForEach(SearchViewModel.Mode.allCases) { mode in
        Button {
          Task { await viewModel.selectMode(mode) }
        } label: {
          VStack(spacing: 0) {
            Text(i18n.t(mode == .song ? "search_type_music" : "search_type_songlist"))
              .font(.system(size: 15))
              .foregroundColor(
                viewModel.mode == mode
                  ? themeManager.color("c-primary-font-active")
                  : themeManager.color("c-font")
              )
              .padding(.horizontal, 2)
              .padding(.vertical, 3)
            Rectangle()
              .fill(
                viewModel.mode == mode
                  ? themeManager.color("c-primary-background-active")
                  : Color.clear
              )
              .frame(height: 1.5)
          }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
      }
      Spacer()
    }
    .padding(.leading, 7)
  }

  // MARK: - 内容区（空态 / 结果 + 联想浮层）

  private var content: some View {
    ZStack(alignment: .top) {
      if trimmedKeyword.isEmpty {
        SearchBlankView(
          hotKeywords: viewModel.hotKeywords,
          history: viewModel.history,
          onSearch: { keyword in
            isSearchFocused = false
            Task { await viewModel.selectKeyword(keyword) }
          },
          onClearHistory: { viewModel.clearHistory() },
          onRemoveHistory: { viewModel.removeHistory($0) }
        )
      } else if viewModel.didSearch {
        resultsView
      } else {
        Color.clear
      }

      if isSearchFocused && !viewModel.suggestions.isEmpty {
        TipSearchOverlay(
          tips: viewModel.suggestions,
          onSelect: { keyword in
            isSearchFocused = false
            Task { await viewModel.selectKeyword(keyword) }
          },
          onDismiss: { viewModel.hideSuggestions() }
        )
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  @ViewBuilder
  private var resultsView: some View {
    if viewModel.mode == .song {
      OnlineListView(
        songs: viewModel.songs,
        status: viewModel.listStatus,
        showSource: viewModel.source == "all" ? true : nil,
        isMultiSelect: $isMultiSelect,
        playback: playback,
        onLoadMore: { Task { await viewModel.loadMore() } },
        onRefresh: { Task { await viewModel.search() } }
      )
    } else {
      songListResults
    }
  }

  // MARK: - 歌单结果网格（对照 SonglistList：自适应列数最少 2）

  private var songListResults: some View {
    ScrollView(showsIndicators: false) {
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 10, alignment: .top)],
        alignment: .leading,
        spacing: 12
      ) {
        ForEach(Array(viewModel.songLists.enumerated()), id: \.element.id) { index, list in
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
            songListCard(list)
          }
          .buttonStyle(.plain)
          .onAppear {
            if index == viewModel.songLists.count - 1, viewModel.songListStatus == .idle {
              Task { await viewModel.loadMoreSongLists() }
            }
          }
        }
      }
      .padding(15)

      songListFooter
        .padding(.bottom, 15)
    }
  }

  private func songListCard(_ list: OnlineSongList) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      CoverArt(url: list.img, seed: list.id, radius: 4)
        .overlay(alignment: .topTrailing) {
          Text(sourceName(list.source))
            .font(.system(size: 9))
            .foregroundColor(.white)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(Color.black.opacity(0.3))
            .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
            .padding(3)
        }
      Text(list.name)
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  @ViewBuilder
  private var songListFooter: some View {
    switch viewModel.songListStatus {
    case .idle:
      EmptyView()
    case .loading:
      HStack(spacing: 6) {
        ProgressView()
        Text(i18n.t("list_loading"))
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
      }
      .frame(maxWidth: .infinity)
      .padding(10)
    case .end:
      Text(i18n.t("list_end"))
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font-label"))
        .frame(maxWidth: .infinity)
        .padding(10)
    case .error:
      Button {
        Task { await viewModel.loadMoreSongLists() }
      } label: {
        Text(i18n.t("list_error"))
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(maxWidth: .infinity)
          .padding(10)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
  }

  // MARK: - Helpers

  private func submitSearch() {
    isSearchFocused = false
    Task { await viewModel.search() }
  }

  /// 源名受 common.sourceNameType（alias 别名 / real 原名），对照 useSourceListI18n
  private func sourceName(_ id: String) -> String {
    let type = settings.string("common.sourceNameType")
    return i18n.t("source_\(type)_\(id)")
  }
}

#Preview {
  let container = PreviewContainer.make()
  let viewModel = SearchViewModel(service: PreviewFakeSearchService())
  return SearchView(
    viewModel: viewModel,
    playback: container.playback,
    songListService: PreviewFakeSongListService()
  )
  .previewEnvironment(container)
}
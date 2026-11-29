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
  let artistService: OnlineArtistProviding

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings

  @FocusState private var isSearchFocused: Bool

  private var trimmedKeyword: String {
    viewModel.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  var body: some View {
    VStack(spacing: 0) {
      headerBar
      content
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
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

  // MARK: - 顶栏（对照 Search/HeaderBar：高 38 + 底部分隔线）

  private var headerBar: some View {
    HStack(spacing: 0) {
      typeSelector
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

  /// 歌曲/歌单切换（胶囊下拉）
  private var typeSelector: some View {
    Menu {
      ForEach(SearchViewModel.Mode.allCases) { mode in
        Button {
          Task { await viewModel.selectMode(mode) }
        } label: {
          if viewModel.mode == mode {
            Label(modeTitle(mode), systemImage: "checkmark")
          } else {
            Text(modeTitle(mode))
          }
        }
      }
    } label: {
      HStack(spacing: 6) {
        Text(modeTitle(viewModel.mode))
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-font"))
          .lineLimit(1)
          .frame(maxWidth: .infinity, alignment: .leading)
        Image(systemName: "chevron.down")
          .font(.system(size: 11, weight: .semibold))
          .foregroundColor(themeManager.color("c-font-label"))
      }
      .padding(.horizontal, 8)
      .frame(width: 84, height: 28)
      .background(themeManager.color("c-content-background"))
      .clipShape(Capsule())
      .overlay(
        Capsule().stroke(themeManager.color("c-border-background"), lineWidth: 1)
      )
      .contentShape(Rectangle())
    }
  }

  private func modeTitle(_ mode: SearchViewModel.Mode) -> String {
    switch mode {
    case .song: return i18n.t("search_type_music")
    case .songList: return i18n.t("search_type_songlist")
    case .artist: return i18n.t("search_type_artist")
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
    switch viewModel.mode {
    case .song:
      OnlineListView(
        songs: viewModel.songs,
        status: viewModel.listStatus,
        showSource: viewModel.source == "all" ? true : nil,
        playback: playback,
        onLoadMore: { Task { await viewModel.loadMore() } },
        onRefresh: { Task { await viewModel.search() } }
      )
    case .songList:
      songListResults
    case .artist:
      artistResults
    }
  }

  private var artistResults: some View {
    ScrollView(showsIndicators: false) {
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 10, alignment: .top)],
        alignment: .leading,
        spacing: 12
      ) {
        ForEach(Array(viewModel.artists.enumerated()), id: \.offset) { index, artist in
          NavigationLink {
            ArtistDetailView(
              service: artistService,
              artist: artist,
              playback: playback
            )
          } label: {
            artistCard(artist)
          }
          .buttonStyle(.plain)
          .onAppear {
            if index == viewModel.artists.count - 1, viewModel.artistStatus == .idle {
              Task { await viewModel.loadMoreArtists() }
            }
          }
        }
      }
      .padding(15)

      artistFooter
        .padding(.bottom, 15)
    }
  }

  private func artistCard(_ artist: OnlineArtist) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      CoverArt(url: artist.img, seed: artist.id, radius: 4)
        .overlay(alignment: .topTrailing) {
          Text(sourceName(artist.source))
            .font(.system(size: 9))
            .foregroundColor(.white)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(Color.black.opacity(0.3))
            .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
            .padding(3)
        }
      Text(artist.name)
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  @ViewBuilder
  private var artistFooter: some View {
    switch viewModel.artistStatus {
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
      Text(i18n.t("list_error"))
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font-label"))
        .frame(maxWidth: .infinity)
        .padding(10)
        .onTapGesture {
          Task { await viewModel.retryArtistSearch() }
        }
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

struct ArtistDetailView: View {
  @ObservedObject var playback: PlaybackController
  @StateObject private var viewModel: ArtistDetailViewModel
  private let artistService: OnlineArtistProviding
  private let artist: OnlineArtist

  @State private var section: ArtistDetailViewModel.Section = .songs
  @State private var chromeID: UUID?
  @State private var showDescription = false
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var detailChrome: DetailChromeState
  @Environment(\.dismiss) private var dismiss

  init(
    service: OnlineArtistProviding,
    artist: OnlineArtist,
    playback: PlaybackController
  ) {
    self.artistService = service
    self.artist = artist
    self.playback = playback
    _viewModel = StateObject(wrappedValue: ArtistDetailViewModel(service: service, artist: artist))
  }

  var body: some View {
    VStack(spacing: 0) {
      artistHeader
      artistTabs
      content
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .navigationBarHidden(true)
    .onAppear {
      chromeID = detailChrome.push(title: displayName, onBack: { dismiss() })
    }
    .onDisappear {
      if let chromeID { detailChrome.remove(id: chromeID) }
      chromeID = nil
    }
    .sheet(isPresented: $showDescription) {
      ArtistDescriptionSheet(title: displayName, description: viewModel.detail.desc ?? "")
    }
    .task {
      if !viewModel.hasLoadedOnce {
        await viewModel.load()
      }
    }
  }

  private var artistTabs: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        artistTab(.songs, title: i18n.t("artist_tab_songs"))
        artistTab(.albums, title: i18n.t("artist_tab_albums"))
      }
      .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40)
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
    .frame(height: 41)
    .background(themeManager.color("c-content-background"))
    .overlay(alignment: .bottom) { selectionUnderline }
  }

  private var selectionUnderline: some View {
    HStack(spacing: 0) {
      Rectangle()
        .fill(section == .songs ? themeManager.color("c-primary-background-active") : Color.clear)
      Rectangle()
        .fill(section == .albums ? themeManager.color("c-primary-background-active") : Color.clear)
    }
    .frame(height: 2)
    .allowsHitTesting(false)
  }

  private func artistTab(_ target: ArtistDetailViewModel.Section, title: String) -> some View {
    Text(title)
      .font(.system(size: 14, weight: section == target ? .semibold : .regular))
      .foregroundColor(themeManager.color(section == target ? "c-primary-font-active" : "c-font-label"))
      .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40)
      .contentShape(Rectangle())
      .onTapGesture { section = target }
  }

  private var artistHeader: some View {
    VStack(spacing: 0) {
      HStack(alignment: .top, spacing: 12) {
        CoverArt(url: viewModel.detail.img ?? artist.img, seed: artist.id, radius: 6)
          .frame(width: 96, height: 96)
          .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        VStack(alignment: .leading, spacing: 5) {
          LazyVGrid(
            columns: [GridItem(.flexible()), GridItem(.flexible())],
            alignment: .leading,
            spacing: 5
          ) {
            ForEach(Array(viewModel.detail.infos.enumerated()), id: \.offset) { _, info in
              HStack(spacing: 6) {
                Text(info.label)
                  .font(.system(size: 12))
                  .foregroundColor(themeManager.color("c-font-label"))
                Text(info.value)
                  .font(.system(size: 12))
                  .foregroundColor(themeManager.color("c-font"))
                  .lineLimit(1)
              }
            }
          }
          Spacer(minLength: 0)
          VStack(alignment: .leading, spacing: 3) {
            if let desc = viewModel.detail.desc, !desc.isEmpty {
              Text(desc)
                .font(.system(size: 12))
                .foregroundColor(themeManager.color("c-font-label"))
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture { showDescription = true }
            }
            if viewModel.detailLoadFailed {
              Text(i18n.t("list_error"))
                .font(.system(size: 11))
                .foregroundColor(themeManager.color("c-font-label"))
                .onTapGesture {
                  Task { await viewModel.reloadDetail() }
                }
            }
          }
        }
        .frame(maxWidth: .infinity, minHeight: 96, maxHeight: 96, alignment: .leading)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 10)
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
    .background(themeManager.color("c-content-background"))
  }

  @ViewBuilder
  private var content: some View {
    switch section {
    case .songs:
      VStack(spacing: 0) {
        playAllButton
        OnlineListView(
          songs: viewModel.songs,
          status: viewModel.songStatus,
          playback: playback,
          onLoadMore: { Task { await retrySongs() } },
          onRefresh: { Task { await viewModel.reloadSongs() } },
          errorView: AnyView(
            Text(i18n.t("list_error"))
              .font(.system(size: 12))
              .foregroundColor(themeManager.color("c-font-label"))
              .frame(maxWidth: .infinity)
              .padding(10)
              .contentShape(Rectangle())
              .onTapGesture { Task { await retrySongs() } }
          ),
          showsBuiltInHeader: false
        )
      }
    case .albums:
      albumResults
    }
  }

  private func retrySongs() async {
    if viewModel.songs.isEmpty {
      await viewModel.reloadSongs()
    } else {
      await viewModel.loadMoreSongs()
    }
  }

  private var albumResults: some View {
    ScrollView(showsIndicators: false) {
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 110, maximum: 180), spacing: 12, alignment: .top)],
        alignment: .leading,
        spacing: 14
      ) {
        ForEach(Array(viewModel.albums.enumerated()), id: \.element.id) { index, album in
          NavigationLink {
            SongListDetailView(
              service: ArtistAlbumSongListService(
                artistService: artistService,
                artist: artist,
                album: album
              ),
              source: album.source,
              id: album.id,
              title: album.name,
              cover: album.img,
              listInfo: album,
              playback: playback
            )
          } label: {
            albumCard(album)
          }
          .buttonStyle(.plain)
          .onAppear {
            if index == viewModel.albums.count - 1, viewModel.albumStatus == .idle {
              Task { await viewModel.loadMoreAlbums() }
            }
          }
        }
      }
      .padding(15)
      albumFooter
        .padding(.bottom, 15)
    }
    .refreshable {
      await viewModel.reloadAlbums()
    }
  }

  private func albumCard(_ album: OnlineSongList) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      CoverArt(url: album.img, seed: album.id, radius: 4)
      Text(album.name)
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  @ViewBuilder
  private var albumFooter: some View {
    switch viewModel.albumStatus {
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
      Text(i18n.t("list_error"))
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font-label"))
        .frame(maxWidth: .infinity)
        .padding(10)
        .contentShape(Rectangle())
        .onTapGesture {
          Task { await viewModel.reloadAlbums() }
        }
    }
  }

  private var playAllButton: some View {
    HStack {
      Button {
        guard !viewModel.songs.isEmpty else { return }
        playback.play(
          queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
          startingAt: 0
        )
      } label: {
        HStack(spacing: 4) {
          Image(systemName: "play.fill")
            .font(.system(size: 10, weight: .bold))
          Text(i18n.t("play_all"))
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(LxTheme.gradient)
        .clipShape(Capsule())
      }
      .buttonStyle(.plain)
      .disabled(viewModel.songs.isEmpty)
      .opacity(viewModel.songs.isEmpty ? 0.5 : 1)
      Spacer()
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(themeManager.color("c-content-background"))
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  private var displayName: String {
    if !viewModel.detail.name.isEmpty { return viewModel.detail.name }
    return artist.name
  }
}

struct ArtistDescriptionSheet: View {
  let title: String
  let description: String
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Text(title)
          .font(.system(size: 16, weight: .semibold))
          .foregroundColor(themeManager.color("c-font"))
          .lineLimit(1)
        Spacer()
        Button(i18n.t("done")) { dismiss() }
          .buttonStyle(.plain)
          .foregroundColor(themeManager.color("c-primary"))
      }
      .padding(.horizontal, 15)
      .frame(height: 48)
      .background(themeManager.color("c-content-background"))
      ScrollView {
        Text(description)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
          .frame(maxWidth: .infinity, alignment: .topLeading)
          .padding(15)
      }
    }
    .background(themeManager.color("c-app-background"))
  }
}

#Preview {
  let container = PreviewContainer.make()
  let viewModel = SearchViewModel(
    service: PreviewFakeSearchService(),
    artistService: PreviewFakeArtistService()
  )
  return SearchView(
    viewModel: viewModel,
    playback: container.playback,
    songListService: PreviewFakeSongListService(),
    artistService: PreviewFakeArtistService()
  )
  .previewEnvironment(container)
}

#Preview("Artist Detail") {
  let container = PreviewContainer.make()
  let artist = OnlineArtist(
    id: "wy-artist",
    name: "周杰伦",
    img: nil,
    desc: nil,
    infos: [],
    source: "wy",
    raw: [:]
  )
  return ArtistDetailView(
    service: PreviewFakeArtistService(),
    artist: artist,
    playback: container.playback
  )
  .previewEnvironment(container)
  .environmentObject(DetailChromeState())
}

#Preview("Artist Description") {
  let container = PreviewContainer.make()
  return ArtistDescriptionSheet(
    title: "周杰伦",
    description: "周杰伦，华语流行歌手、音乐人。"
  )
  .previewEnvironment(container)
}

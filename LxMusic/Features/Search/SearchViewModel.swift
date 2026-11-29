import Foundation

/// 搜索页状态，对照 Android `screens/Home/Views/Search`（HeaderBar 音源/输入、
/// SearchTypeSelector 类型、TipList 联想、BlankView 热搜/历史、MusicList/SonglistList 结果）。
@MainActor
final class SearchViewModel: ObservableObject {
  enum Mode: String, CaseIterable, Identifiable {
    case song = "歌曲"
    case songList = "歌单"
    case artist = "艺人"
    var id: String { rawValue }
  }

  struct Platform: Identifiable, Equatable {
    let id: String
    let name: String
  }

  /// 单曲搜索音源（对照 store/search/music/state.sources）
  static let sourceIds = ["kw", "kg", "tx", "wy", "mg"]
  /// 歌单搜索音源（对照 store/search/songlist/state.sources：SDK 内含 songList.search 的源）
  static let songListSourceIds = ["kw", "kg", "tx", "wy", "mg"]
  static let artistSourceIds = ["kw", "kg", "tx", "wy", "mg"]

  static let platforms: [Platform] = [
    Platform(id: "all", name: "全部"),
    Platform(id: "kw", name: "酷我"),
    Platform(id: "kg", name: "酷狗"),
    Platform(id: "tx", name: "QQ"),
    Platform(id: "wy", name: "网易"),
    Platform(id: "mg", name: "咪咕"),
  ]

  private static func artistNameKey(_ name: String) -> String {
    name
      .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
      .components(separatedBy: .whitespacesAndNewlines)
      .joined()
  }

  private static func artistsWithBorrowedImages(_ artists: [OnlineArtist]) -> [OnlineArtist] {
    var images: [String: String] = [:]
    for artist in artists {
      guard let image = artist.img, !image.isEmpty else { continue }
      let key = artistNameKey(artist.name)
      if images[key] == nil { images[key] = image }
    }
    return artists.map { artist in
      guard (artist.img?.isEmpty ?? true),
            let image = images[artistNameKey(artist.name)] else { return artist }
      var raw = artist.raw
      raw["img"] = .string(image)
      return OnlineArtist(
        id: artist.id,
        name: artist.name,
        img: image,
        desc: artist.desc,
        infos: artist.infos,
        source: artist.source,
        raw: raw
      )
    }
  }

  @Published var keyword = ""
  @Published var source = "all"
  @Published var mode: Mode = .song
  @Published private(set) var songs: [OnlineSong] = []
  @Published private(set) var songLists: [OnlineSongList] = []
  @Published private(set) var artists: [OnlineArtist] = []
  @Published private(set) var suggestions: [String] = []
  @Published private(set) var hotKeywords: [String] = []
  @Published private(set) var history: [String] = []
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var songListPage = 1
  @Published private(set) var songListAllPage = 1
  @Published private(set) var artistPage = 1
  @Published private(set) var artistAllPage = 1
  @Published private(set) var didSearch = false
  @Published private(set) var loadFailed = false
  @Published var errorMessage: String?

  private let service: OnlineSearching
  private let artistService: OnlineArtistProviding
  private let historyStore: SearchHistoryStore
  private let tipDebounce: TimeInterval
  private var tipTask: Task<Void, Never>?

  init(
    service: OnlineSearching,
    artistService: OnlineArtistProviding,
    historyStore: SearchHistoryStore = SearchHistoryStore(),
    tipDebounce: TimeInterval = 0.5
  ) {
    self.service = service
    self.artistService = artistService
    self.historyStore = historyStore
    self.tipDebounce = tipDebounce
    history = historyStore.load()
  }

  /// 当前类型可选音源（单曲/歌单各自支持的源 + all 聚合）
  var availableSources: [String] {
    let ids: [String]
    switch mode {
    case .song: ids = Self.sourceIds
    case .songList: ids = Self.songListSourceIds
    case .artist: ids = Self.artistSourceIds
    }
    return ids + ["all"]
  }

  /// 单曲结果分页状态（对照 Android MusicList：maxPage <= page → end）
  var listStatus: OnlineListLoadStatus {
    if isLoading || isLoadingMore { return .loading }
    if loadFailed { return .error }
    if didSearch && page >= allPage { return .end }
    return .idle
  }

  /// 歌单结果分页状态
  var songListStatus: OnlineListLoadStatus {
    if isLoading || isLoadingMore { return .loading }
    if loadFailed { return .error }
    if didSearch && songListPage >= songListAllPage { return .end }
    return .idle
  }

  var artistStatus: OnlineListLoadStatus {
    if isLoading || isLoadingMore { return .loading }
    if loadFailed { return .error }
    if didSearch && source != "all" && artistPage >= artistAllPage { return .end }
    return .idle
  }

  func loadInitial() async {
    history = historyStore.load()
    await loadHotSearch()
  }

  /// 热搜按当前音源加载（all → kw；失败回退 kw），对照 BlankView/HotSearch.show(source)
  func loadHotSearch() async {
    let target = source == "all" ? "kw" : source
    if let list = try? await service.hotSearch(source: target) {
      hotKeywords = list
    } else if let list = try? await service.hotSearch(source: "kw") {
      hotKeywords = list
    }
  }

  func selectSource(_ source: String) async {
    guard source != self.source, availableSources.contains(source) else { return }
    self.source = source
    requestSuggestions()
    if keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      await loadHotSearch()
    }
    guard didSearch else { return }
    await search()
  }

  func selectMode(_ mode: Mode) async {
    guard mode != self.mode else { return }
    self.mode = mode
    if !availableSources.contains(source) {
      source = availableSources.first ?? "all"
    }
    suggestions = []
    guard didSearch else { return }
    await search()
  }

  /// 联想（对照 TipList：debounce 后调 tipSearch；服务仅 kw 支持）
  func requestSuggestions() {
    tipTask?.cancel()
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard source == "kw", mode == .song, !text.isEmpty else {
      suggestions = []
      return
    }
    tipTask = Task { [weak self] in
      guard let self else { return }
      try? await Task.sleep(nanoseconds: UInt64(tipDebounce * 1_000_000_000))
      guard !Task.isCancelled else { return }
      let items = (try? await service.tipSearch(keyword: text)) ?? []
      guard !Task.isCancelled else { return }
      suggestions = items
    }
  }

  /// 失焦/点击浮层背景时隐藏联想（对照 TipList.hide）
  func hideSuggestions() {
    tipTask?.cancel()
    suggestions = []
  }

  func search() async {
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    keyword = text
    tipTask?.cancel()
    suggestions = []
    errorMessage = nil
    loadFailed = false
    didSearch = true
    page = 1
    allPage = 1
    songListPage = 1
    songListAllPage = 1
    artistPage = 1
    artistAllPage = 1
    songs = []
    songLists = []
    artists = []
    historyStore.add(text)
    history = historyStore.load()

    switch mode {
    case .songList:
      await searchSongLists(text: text)
    case .artist:
      isLoading = true
      if source == "all" {
        await searchAllArtists(text: text)
      } else {
        do {
          let result = try await artistService.artistSearch(
            source: source, text: text, page: 1, limit: 20
          )
          artists = result.list
          artistAllPage = result.allPage
        } catch {
          loadFailed = true
          errorMessage = error.localizedDescription
        }
      }
      isLoading = false
    case .song:
      isLoading = true
      if source == "all" {
        await searchAll(text: text)
      } else {
        do {
          let result = try await service.search(
            source: source, text: text, page: 1, limit: 30
          )
          songs = result.list
          allPage = result.allPage
        } catch {
          loadFailed = true
          errorMessage = error.localizedDescription
        }
      }
      isLoading = false
    }
  }

  func retryArtistSearch() async {
    guard mode == .artist,
          !keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    await search()
  }

  func loadMore() async {
    guard mode == .song, source != "all", page < allPage, !isLoadingMore, !isLoading else { return }
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = page + 1
      let result = try await service.search(
        source: source, text: text, page: next, limit: 30
      )
      songs += result.list
      page = next
      allPage = result.allPage
      loadFailed = false
    } catch {
      loadFailed = true
    }
  }

  func loadMoreSongLists() async {
    guard mode == .songList, source != "all", songListPage < songListAllPage,
          !isLoadingMore, !isLoading else { return }
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = songListPage + 1
      let result = try await service.songListSearch(
        source: source, text: text, page: next, limit: 20
      )
      songLists += result.list
      songListPage = next
      songListAllPage = result.allPage
      loadFailed = false
    } catch {
      loadFailed = true
    }
  }

  func loadMoreArtists() async {
    guard mode == .artist, source != "all", artistPage < artistAllPage,
          !isLoadingMore, !isLoading else { return }
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = artistPage + 1
      let result = try await artistService.artistSearch(
        source: source, text: text, page: next, limit: 20
      )
      artists += result.list
      artistPage = next
      artistAllPage = result.allPage
      loadFailed = false
    } catch {
      loadFailed = true
    }
  }

  func selectKeyword(_ text: String) async {
    keyword = text
    tipTask?.cancel()
    suggestions = []
    await search()
  }

  func reset() {
    keyword = ""
    tipTask?.cancel()
    suggestions = []
    songs = []
    songLists = []
    artists = []
    didSearch = false
    page = 1
    allPage = 1
    songListPage = 1
    songListAllPage = 1
    artistPage = 1
    artistAllPage = 1
    loadFailed = false
    errorMessage = nil
  }

  func prepare(query: String) {
    reset()
    source = "all"
    mode = .song
    keyword = query
  }

  func prepareSongList() {
    reset()
    source = "all"
    mode = .songList
  }

  func prepareArtist() {
    reset()
    source = "all"
    mode = .artist
  }

  func clearHistory() {
    historyStore.clear()
    history = []
  }

  /// 历史胶囊长按单删（对照 HistorySearch.removeHistoryWord）
  func removeHistory(_ keyword: String) {
    historyStore.remove(keyword)
    history = historyStore.load()
  }

  private func searchAll(text: String) async {
    let platforms = Self.sourceIds
    let results = await withTaskGroup(
      of: (Int, Result<OnlineSearchResult, Error>).self
    ) { group in
      for (index, platform) in platforms.enumerated() {
        group.addTask { [service] in
          do {
            let result = try await service.search(
              source: platform, text: text, page: 1, limit: 30
            )
            return (index, .success(result))
          } catch {
            return (index, .failure(error))
          }
        }
      }
      var collected: [(Int, Result<OnlineSearchResult, Error>)] = []
      for await item in group {
        collected.append(item)
      }
      return collected.sorted { $0.0 < $1.0 }.map(\.1)
    }

    var merged: [OnlineSong] = []
    var firstError: Error?
    for result in results {
      switch result {
      case .success(let value):
        merged += value.list
      case .failure(let error):
        if firstError == nil { firstError = error }
      }
    }
    songs = merged
    allPage = 1
    if merged.isEmpty, let firstError {
      loadFailed = true
      errorMessage = firstError.localizedDescription
    }
  }

  private func searchAllArtists(text: String) async {
    let platforms = Self.artistSourceIds
    let results = await withTaskGroup(
      of: (Int, Result<OnlineArtistSearchResult, Error>).self
    ) { group in
      for (index, platform) in platforms.enumerated() {
        group.addTask { [artistService] in
          do {
            let result = try await artistService.artistSearch(
              source: platform, text: text, page: 1, limit: 20
            )
            return (index, .success(result))
          } catch {
            return (index, .failure(error))
          }
        }
      }
      var collected: [(Int, Result<OnlineArtistSearchResult, Error>)] = []
      for await item in group {
        collected.append(item)
      }
      return collected.sorted { $0.0 < $1.0 }.map(\.1)
    }

    var merged: [OnlineArtist] = []
    var successCount = 0
    var firstError: Error?
    for result in results {
      switch result {
      case .success(let value):
        successCount += 1
        merged += value.list
      case .failure(let error):
        if firstError == nil { firstError = error }
      }
    }
    artists = Self.artistsWithBorrowedImages(merged)
    artistPage = 1
    artistAllPage = 1
    if successCount == 0, let firstError {
      loadFailed = true
      errorMessage = firstError.localizedDescription
    }
  }

  private func searchSongLists(text: String) async {
    isLoading = true
    defer { isLoading = false }
    if source == "all" {
      var merged: [OnlineSongList] = []
      var firstError: Error?
      for platform in Self.songListSourceIds {
        do {
          let result = try await service.songListSearch(
            source: platform, text: text, page: 1, limit: 20
          )
          merged += result.list
        } catch {
          if firstError == nil { firstError = error }
        }
      }
      songLists = merged
      songListAllPage = 1
      if merged.isEmpty, let firstError {
        loadFailed = true
        errorMessage = firstError.localizedDescription
      }
    } else {
      do {
        let result = try await service.songListSearch(
          source: source, text: text, page: 1, limit: 20
        )
        songLists = result.list
        songListAllPage = result.allPage
      } catch {
        loadFailed = true
        errorMessage = error.localizedDescription
      }
    }
    songListPage = 1
  }
}

@MainActor
final class ArtistDetailViewModel: ObservableObject {
  enum Section: String, CaseIterable, Identifiable {
    case songs = "歌曲"
    case albums = "专辑"
    var id: String { rawValue }
  }

  @Published private(set) var detail: OnlineArtistDetail
  @Published private(set) var songs: [OnlineSong] = []
  @Published private(set) var albums: [OnlineSongList] = []
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingDetail = false
  @Published private(set) var isLoadingMoreSongs = false
  @Published private(set) var isLoadingMoreAlbums = false
  @Published private(set) var songPage = 1
  @Published private(set) var songAllPage = 1
  @Published private(set) var albumPage = 1
  @Published private(set) var albumAllPage = 1
  @Published private(set) var detailLoadFailed = false
  @Published private(set) var songLoadFailed = false
  @Published private(set) var albumLoadFailed = false
  @Published var errorMessage: String?

  let artist: OnlineArtist
  private let service: OnlineArtistProviding
  private var hasLoaded = false

  var hasLoadedOnce: Bool { hasLoaded }

  init(service: OnlineArtistProviding, artist: OnlineArtist) {
    self.service = service
    self.artist = artist
    detail = OnlineArtistDetail(raw: artist.raw, fallbackSource: artist.source, fallback: artist)
  }

  var songStatus: OnlineListLoadStatus {
    if isLoading || isLoadingMoreSongs { return .loading }
    if songLoadFailed { return .error }
    if hasLoaded && songPage >= songAllPage { return .end }
    return .idle
  }

  var albumStatus: OnlineListLoadStatus {
    if isLoading || isLoadingMoreAlbums { return .loading }
    if albumLoadFailed { return .error }
    if hasLoaded && albumPage >= albumAllPage { return .end }
    return .idle
  }

  func load() async {
    guard !isLoading else { return }
    isLoading = true
    defer {
      isLoading = false
      hasLoaded = true
    }
    errorMessage = nil
    async let detail: Void = fetchDetail()
    async let songs: Void = fetchSongs(page: 1, appending: false)
    async let albums: Void = fetchAlbums(page: 1, appending: false)
    _ = await (detail, songs, albums)
  }

  func reloadDetail() async {
    guard !isLoading, !isLoadingDetail else { return }
    isLoadingDetail = true
    defer { isLoadingDetail = false }
    await fetchDetail()
  }

  func reloadSongs() async {
    guard !isLoading, !isLoadingMoreSongs else { return }
    isLoadingMoreSongs = true
    defer { isLoadingMoreSongs = false }
    await fetchSongs(page: 1, appending: false)
  }

  func reloadAlbums() async {
    guard !isLoading, !isLoadingMoreAlbums else { return }
    isLoadingMoreAlbums = true
    defer { isLoadingMoreAlbums = false }
    await fetchAlbums(page: 1, appending: false)
  }

  func loadMoreSongs() async {
    guard hasLoaded, songPage < songAllPage, !isLoadingMoreSongs, !isLoading else { return }
    isLoadingMoreSongs = true
    defer { isLoadingMoreSongs = false }
    await fetchSongs(page: songPage + 1, appending: true)
  }

  func loadMoreAlbums() async {
    guard hasLoaded, albumPage < albumAllPage, !isLoadingMoreAlbums, !isLoading else { return }
    isLoadingMoreAlbums = true
    defer { isLoadingMoreAlbums = false }
    await fetchAlbums(page: albumPage + 1, appending: true)
  }

  private func fetchDetail() async {
    do {
      detail = try await service.artistDetail(source: artist.source, artist: artist)
      detailLoadFailed = false
    } catch {
      detailLoadFailed = true
      errorMessage = error.localizedDescription
    }
  }

  private func fetchSongs(page: Int, appending: Bool) async {
    do {
      let result = try await service.artistSongs(
        source: artist.source, artist: artist, page: page, limit: 20
      )
      if appending {
        songs += result.list
      } else {
        songs = result.list
      }
      songPage = page
      songAllPage = result.allPage
      songLoadFailed = false
      hasLoaded = true
    } catch {
      songLoadFailed = true
      errorMessage = error.localizedDescription
    }
  }

  private func fetchAlbums(page: Int, appending: Bool) async {
    do {
      let result = try await service.artistAlbums(
        source: artist.source, artist: artist, page: page, limit: 20
      )
      if appending {
        albums += result.list
      } else {
        albums = result.list
      }
      albumPage = page
      albumAllPage = result.allPage
      albumLoadFailed = false
      hasLoaded = true
    } catch {
      albumLoadFailed = true
      errorMessage = error.localizedDescription
    }
  }
}
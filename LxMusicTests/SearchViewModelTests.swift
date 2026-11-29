import XCTest
@testable import LxMusic

private actor ArtistRequestGate {
  private var arrived = 0
  private var waiters: [Int: CheckedContinuation<Bool, Never>] = [:]

  func waitForAll(expected: Int) async -> Bool {
    arrived += 1
    let id = arrived
    if arrived >= expected {
      let pending = waiters
      waiters.removeAll()
      for waiter in pending.values { waiter.resume(returning: true) }
      return true
    }
    return await withCheckedContinuation { continuation in
      waiters[id] = continuation
      Task.detached {
        try? await Task.sleep(nanoseconds: 500_000_000)
        await self.release(id)
      }
    }
  }

  private func release(_ id: Int) {
    guard let waiter = waiters.removeValue(forKey: id) else { return }
    waiter.resume(returning: false)
  }
}

private actor SearchAttemptCounter {
  private var value = 0

  func current() -> Int { value }

  func next() -> Int {
    value += 1
    return value
  }
}

private func fakeArtistResult(source: String, text: String, page: Int) -> OnlineArtistSearchResult {
  OnlineArtistSearchResult(
    list: [OnlineArtist(raw: [
      "id": .string("\(source)-artist"),
      "name": .string(text),
      "source": .string(source),
    ], fallbackSource: source)],
    allPage: 2,
    total: 10,
    limit: 20,
    source: source
  )
}

private final class FakeSearchService: OnlineSearching, OnlineArtistProviding {
  var searchHandler: (String, String, Int) async throws -> OnlineSearchResult
  var tipHandler: (String) async throws -> [String]
  var hotHandler: (String) async throws -> [String]
  var songListHandler: (String, String, Int) async throws -> OnlineSongListResult
  var artistHandler: (String, String, Int) async throws -> OnlineArtistSearchResult
  var artistDetailHandler: (String, OnlineArtist) async throws -> OnlineArtistDetail
  var artistSongsHandler: (String, OnlineArtist, Int) async throws -> OnlineSearchResult
  var artistAlbumsHandler: (String, OnlineArtist, Int) async throws -> OnlineSongListResult
  var artistAlbumSongsHandler: (String, OnlineArtist, OnlineSongList, Int) async throws -> OnlineSearchResult
  private let lock = NSLock()
  private var recordedSources: [String] = []
  private var recordedArtistSources: [String] = []
  private var recordedArtistSongPages: [Int] = []
  private var recordedArtistAlbumPages: [Int] = []

  var searchedSources: [String] {
    lock.lock()
    defer { lock.unlock() }
    return recordedSources
  }

  var artistSearchedSources: [String] {
    lock.lock()
    defer { lock.unlock() }
    return recordedArtistSources
  }

  var artistSongPages: [Int] {
    lock.lock()
    defer { lock.unlock() }
    return recordedArtistSongPages
  }

  var artistAlbumPages: [Int] {
    lock.lock()
    defer { lock.unlock() }
    return recordedArtistAlbumPages
  }

  init() {
    searchHandler = { source, text, page in
      OnlineSearchResult(
        list: [OnlineSong(raw: [
          "songmid": .string("\(source)-\(page)"),
          "name": .string(text),
          "singer": .string("singer"),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 2,
        total: 60,
        limit: 30,
        source: source
      )
    }
    tipHandler = { _ in ["tip"] }
    hotHandler = { _ in ["hot"] }
    songListHandler = { source, text, page in
      OnlineSongListResult(
        list: [OnlineSongList(raw: [
          "id": .string("\(source)-list"),
          "name": .string(text),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 1,
        total: 1,
        limit: 20,
        source: source
      )
    }
    artistHandler = { source, text, page in
      fakeArtistResult(source: source, text: text, page: page)
    }
    artistDetailHandler = { _, artist in
      OnlineArtistDetail(
        raw: ["name": .string(artist.name), "desc": .string("简介")],
        fallbackSource: artist.source,
        fallback: artist
      )
    }
    artistSongsHandler = { source, _, page in
      OnlineSearchResult(
        list: [previewSong("\(source)-song-\(page)", "晴天", "周杰伦")],
        allPage: 2,
        total: 40,
        limit: 20,
        source: source
      )
    }
    artistAlbumsHandler = { source, _, page in
      OnlineSongListResult(
        list: [previewList("\(source)-album-\(page)", "叶惠美")],
        allPage: 2,
        total: 20,
        limit: 20,
        source: source
      )
    }
    artistAlbumSongsHandler = { source, _, _, page in
      OnlineSearchResult(
        list: [previewSong("\(source)-album-song-\(page)", "晴天", "周杰伦")],
        allPage: 2,
        total: 40,
        limit: 20,
        source: source
      )
    }
  }

  func search(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSearchResult {
    lock.lock()
    recordedSources.append(source)
    lock.unlock()
    return try await searchHandler(source, text, page)
  }
  func tipSearch(keyword: String) async throws -> [String] { try await tipHandler(keyword) }
  func hotSearch(source: String) async throws -> [String] { try await hotHandler(source) }
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    try await songListHandler(source, text, page)
  }
  func artistSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineArtistSearchResult {
    lock.lock()
    recordedArtistSources.append(source)
    lock.unlock()
    return try await artistHandler(source, text, page)
  }
  func artistDetail(source: String, artist: OnlineArtist) async throws -> OnlineArtistDetail {
    try await artistDetailHandler(source, artist)
  }
  func artistSongs(source: String, artist: OnlineArtist, page: Int, limit: Int) async throws -> OnlineSearchResult {
    lock.lock()
    recordedArtistSongPages.append(page)
    lock.unlock()
    return try await artistSongsHandler(source, artist, page)
  }
  func artistAlbums(source: String, artist: OnlineArtist, page: Int, limit: Int) async throws -> OnlineSongListResult {
    lock.lock()
    recordedArtistAlbumPages.append(page)
    lock.unlock()
    return try await artistAlbumsHandler(source, artist, page)
  }
  func artistAlbumSongs(
    source: String,
    artist: OnlineArtist,
    album: OnlineSongList,
    page: Int,
    limit: Int
  ) async throws -> OnlineSearchResult {
    try await artistAlbumSongsHandler(source, artist, album, page)
  }
}

@MainActor
final class SearchViewModelTests: XCTestCase {
  private func makeViewModel(
    service: FakeSearchService = FakeSearchService(),
    defaults: UserDefaults = UserDefaults(suiteName: UUID().uuidString)!
  ) -> SearchViewModel {
    SearchViewModel(
      service: service,
      artistService: service,
      historyStore: SearchHistoryStore(defaults: defaults),
      tipDebounce: 0.05
    )
  }

  func testSearchAllSourcesMergesResults() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.keyword = "test"
    await viewModel.search()

    XCTAssertEqual(viewModel.songs.count, 5)
    XCTAssertEqual(Set(viewModel.songs.map(\.source)), Set(["kw", "kg", "tx", "wy", "mg"]))
    XCTAssertEqual(viewModel.allPage, 1)
    XCTAssertTrue(viewModel.didSearch)
    XCTAssertEqual(viewModel.history.first, "test")
  }

  func testSelectSourceRepeatsSearch() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.keyword = "test"
    await viewModel.search()

    await viewModel.selectSource("kw")

    XCTAssertEqual(viewModel.source, "kw")
    XCTAssertEqual(service.searchedSources.last, "kw")
    XCTAssertEqual(viewModel.songs.first?.source, "kw")
  }

  func testSelectModeRepeatsSearch() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.keyword = "test"
    await viewModel.search()

    await viewModel.selectMode(.songList)

    XCTAssertEqual(viewModel.mode, .songList)
    XCTAssertFalse(viewModel.songLists.isEmpty)
  }

  func testSelectSourceBeforeSearchDoesNotSearch() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)

    await viewModel.selectSource("kw")

    XCTAssertTrue(service.searchedSources.isEmpty)
    XCTAssertFalse(viewModel.didSearch)
  }

  func testSearchSingleSourceSupportsPaging() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.source = "kw"
    viewModel.keyword = "test"
    await viewModel.search()
    XCTAssertEqual(viewModel.songs.count, 1)
    XCTAssertEqual(viewModel.allPage, 2)

    await viewModel.loadMore()
    XCTAssertEqual(viewModel.songs.count, 2)
    XCTAssertEqual(viewModel.page, 2)
    XCTAssertEqual(service.searchedSources, ["kw", "kw"])
  }

  func testSearchSongListMode() async {
    let viewModel = makeViewModel()
    viewModel.mode = .songList
    viewModel.source = "tx"
    viewModel.keyword = "华语"
    await viewModel.search()
    XCTAssertEqual(viewModel.songLists.first?.name, "华语")
    XCTAssertTrue(viewModel.songs.isEmpty)
  }

  func testSuggestionsOnlyForKWSingleMode() async {
    let viewModel = makeViewModel()
    viewModel.source = "kw"
    viewModel.keyword = "周"
    viewModel.requestSuggestions()
    try? await Task.sleep(nanoseconds: 120_000_000)
    XCTAssertEqual(viewModel.suggestions, ["tip"])

    viewModel.source = "all"
    viewModel.requestSuggestions()
    try? await Task.sleep(nanoseconds: 120_000_000)
    XCTAssertTrue(viewModel.suggestions.isEmpty)
  }

  func testHistoryDeduplicatesAndClears() async {
    let viewModel = makeViewModel()
    viewModel.keyword = "a"
    await viewModel.search()
    viewModel.keyword = "b"
    await viewModel.search()
    viewModel.keyword = "a"
    await viewModel.search()
    XCTAssertEqual(viewModel.history, ["a", "b"])

    viewModel.clearHistory()
    XCTAssertTrue(viewModel.history.isEmpty)
  }

  func testEmptyKeywordDoesNotSearch() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.keyword = "   "
    await viewModel.search()
    XCTAssertTrue(viewModel.songs.isEmpty)
    XCTAssertTrue(service.searchedSources.isEmpty)
  }

  func testHotSearchLoadsOnInit() async {
    let viewModel = makeViewModel()
    await viewModel.loadInitial()
    XCTAssertEqual(viewModel.hotKeywords, ["hot"])
    XCTAssertEqual(viewModel.history, [])
  }

  func testArtistModeAggregatesAllSources() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.mode = .artist
    viewModel.keyword = "周杰伦"
    await viewModel.search()

    XCTAssertEqual(viewModel.artists.count, 5)
    XCTAssertEqual(Set(viewModel.artists.map(\.source)), Set(["kw", "kg", "tx", "wy", "mg"]))
    XCTAssertEqual(Set(service.artistSearchedSources), Set(["kw", "kg", "tx", "wy", "mg"]))
    XCTAssertEqual(viewModel.artistPage, 1)
    XCTAssertEqual(viewModel.artistAllPage, 1)
    XCTAssertTrue(viewModel.songs.isEmpty)
    XCTAssertTrue(viewModel.songLists.isEmpty)
  }

  func testArtistAllAggregationBorrowsCoverFromSameNamedSource() async {
    let service = FakeSearchService()
    service.artistHandler = { source, text, _ in
      var raw: [String: JSONValue] = [
        "id": .string("\(source)-artist"),
        "name": .string(source == "tx" ? "其他艺人" : text),
        "source": .string(source),
      ]
      if source == "wy" {
        raw["img"] = .string("https://img.test/artist.jpg")
      }
      return OnlineArtistSearchResult(
        list: [OnlineArtist(raw: raw, fallbackSource: source)],
        allPage: 1,
        total: 1,
        limit: 20,
        source: source
      )
    }
    let viewModel = makeViewModel(service: service)
    viewModel.mode = .artist
    viewModel.keyword = "周杰伦"

    await viewModel.search()

    XCTAssertEqual(viewModel.artists.first(where: { $0.source == "kg" })?.img,
                   "https://img.test/artist.jpg")
    XCTAssertEqual(viewModel.artists.first(where: { $0.source == "tx" })?.img, nil)
  }

  func testArtistAllAggregationStartsRequestsConcurrently() async {
    let service = FakeSearchService()
    let gate = ArtistRequestGate()
    service.artistHandler = { source, text, page in
      guard await gate.waitForAll(expected: 5) else {
        throw NSError(domain: "artist-gate", code: 1)
      }
      return fakeArtistResult(source: source, text: text, page: page)
    }
    let viewModel = makeViewModel(service: service)
    viewModel.mode = .artist
    viewModel.keyword = "周杰伦"

    await viewModel.search()

    XCTAssertEqual(viewModel.artists.count, 5)
    XCTAssertFalse(viewModel.loadFailed)
    XCTAssertEqual(Set(service.artistSearchedSources), Set(["kw", "kg", "tx", "wy", "mg"]))
  }

  func testArtistAllIgnoresFailuresAndKeepsSourceOrder() async {
    let service = FakeSearchService()
    service.artistHandler = { source, text, page in
      if source == "kg" || source == "wy" {
        throw NSError(domain: "artist-search", code: 1)
      }
      return fakeArtistResult(source: source, text: text, page: page)
    }
    let viewModel = makeViewModel(service: service)
    viewModel.mode = .artist
    viewModel.keyword = "周杰伦"

    await viewModel.search()

    XCTAssertEqual(viewModel.artists.map(\.source), ["kw", "tx", "mg"])
    XCTAssertFalse(viewModel.loadFailed)
  }

  func testArtistAllEmptySuccessDoesNotReportFailure() async {
    let service = FakeSearchService()
    service.artistHandler = { source, _, page in
      guard source == "mg" else {
        throw NSError(domain: "artist-search", code: 1)
      }
      return OnlineArtistSearchResult(list: [], allPage: 1, total: 0, limit: 20, source: source)
    }
    let viewModel = makeViewModel(service: service)
    viewModel.mode = .artist
    viewModel.keyword = "周杰伦"

    await viewModel.search()

    XCTAssertTrue(viewModel.artists.isEmpty)
    XCTAssertFalse(viewModel.loadFailed)
  }

  func testArtistErrorFooterRetriesWholeSearch() async {
    let service = FakeSearchService()
    let counter = SearchAttemptCounter()
    service.artistHandler = { source, text, page in
      let call = await counter.next()
      if call <= 5 {
        throw NSError(domain: "artist-search", code: 1)
      }
      return fakeArtistResult(source: source, text: text, page: page)
    }
    let viewModel = makeViewModel(service: service)
    viewModel.mode = .artist
    viewModel.keyword = "周杰伦"
    await viewModel.search()
    XCTAssertTrue(viewModel.loadFailed)
    XCTAssertTrue(viewModel.artists.isEmpty)

    await viewModel.retryArtistSearch()

    XCTAssertFalse(viewModel.loadFailed)
    XCTAssertEqual(viewModel.artists.count, 5)
    let calls = await counter.current()
    XCTAssertEqual(calls, 10)
  }

  func testArtistModeSingleSourcePaging() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.mode = .artist
    viewModel.source = "tx"
    viewModel.keyword = "周杰伦"
    await viewModel.search()

    XCTAssertEqual(viewModel.artists.count, 1)
    XCTAssertEqual(viewModel.artistAllPage, 2)

    await viewModel.loadMoreArtists()

    XCTAssertEqual(viewModel.artists.count, 2)
    XCTAssertEqual(viewModel.artistPage, 2)
    XCTAssertEqual(service.artistSearchedSources, ["tx", "tx"])
  }

  func testSelectArtistModeRepeatsSearchAndLimitsSources() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.keyword = "周杰伦"
    await viewModel.search()

    await viewModel.selectMode(.artist)

    XCTAssertEqual(viewModel.mode, .artist)
    XCTAssertEqual(viewModel.artists.count, 5)
    XCTAssertEqual(Set(viewModel.availableSources), Set(["all", "kw", "kg", "tx", "wy", "mg"]))
  }

  func testPrepareArtistResetsToArtistMode() {
    let viewModel = makeViewModel()
    viewModel.prepare(query: "晴天")
    viewModel.prepareArtist()

    XCTAssertEqual(viewModel.mode, .artist)
    XCTAssertEqual(viewModel.source, "all")
    XCTAssertEqual(viewModel.keyword, "")
    XCTAssertFalse(viewModel.didSearch)
  }

  func testArtistAlbumSongListServiceUsesArtistModule() async throws {
    let service = FakeSearchService()
    let artist = OnlineArtist(
      id: "tx-artist",
      name: "周杰伦",
      img: "https://i/artist.jpg",
      desc: nil,
      infos: [],
      source: "tx",
      raw: [:]
    )
    let album = OnlineSongList(raw: [
      "id": .string("tx-album"),
      "name": .string("叶惠美"),
      "img": .string("https://i/album.jpg"),
      "author": .string("周杰伦"),
      "source": .string("tx"),
    ], fallbackSource: "tx")
    var capturedAlbumID: String?
    service.artistAlbumSongsHandler = { _, _, receivedAlbum, page in
      capturedAlbumID = receivedAlbum.id
      return OnlineSearchResult(
        list: [previewSong("tx-album-song-\(page)", "晴天", "周杰伦")],
        allPage: 1,
        total: 1,
        limit: 20,
        source: "tx"
      )
    }
    let adapter = ArtistAlbumSongListService(
      artistService: service,
      artist: artist,
      album: album
    )

    let detail = try await adapter.songListDetail(
      source: "tx",
      id: album.id,
      page: 1,
      limit: 20
    )

    XCTAssertEqual(capturedAlbumID, "tx-album")
    XCTAssertEqual(detail.info?.name, "叶惠美")
    XCTAssertEqual(detail.info?.img, "https://i/album.jpg")
    XCTAssertEqual(detail.list.first?.name, "晴天")
  }
}

@MainActor
final class ArtistDetailViewModelTests: XCTestCase {
  private func makeArtist() -> OnlineArtist {
    OnlineArtist(
      id: "tx-artist",
      name: "周杰伦",
      img: "https://i/artist.jpg",
      desc: nil,
      infos: [],
      source: "tx",
      raw: [:]
    )
  }

  func testLoadFetchesDetailSongsAndAlbums() async {
    let service = FakeSearchService()
    let viewModel = ArtistDetailViewModel(service: service, artist: makeArtist())

    await viewModel.load()

    XCTAssertEqual(viewModel.detail.name, "周杰伦")
    XCTAssertEqual(viewModel.detail.desc, "简介")
    XCTAssertEqual(viewModel.songs.first?.name, "晴天")
    XCTAssertEqual(viewModel.albums.first?.name, "叶惠美")
    XCTAssertEqual(viewModel.songPage, 1)
    XCTAssertEqual(viewModel.albumPage, 1)
  }

  func testLoadMoreAppendsSongsAndAlbums() async {
    let service = FakeSearchService()
    let viewModel = ArtistDetailViewModel(service: service, artist: makeArtist())
    await viewModel.load()

    await viewModel.loadMoreSongs()
    await viewModel.loadMoreAlbums()

    XCTAssertEqual(viewModel.songs.count, 2)
    XCTAssertEqual(viewModel.albums.count, 2)
    XCTAssertEqual(service.artistSongPages, [1, 2])
    XCTAssertEqual(service.artistAlbumPages, [1, 2])
  }

  func testDetailFailureDoesNotBlockSongsAndAlbums() async {
    let service = FakeSearchService()
    service.artistDetailHandler = { _, _ in
      throw NSError(domain: "artist-detail", code: 1)
    }
    let viewModel = ArtistDetailViewModel(service: service, artist: makeArtist())

    await viewModel.load()

    XCTAssertTrue(viewModel.detailLoadFailed)
    XCTAssertFalse(viewModel.songLoadFailed)
    XCTAssertFalse(viewModel.albumLoadFailed)
    XCTAssertEqual(viewModel.songs.count, 1)
    XCTAssertEqual(viewModel.albums.count, 1)
  }

  func testSongFailureDoesNotPoisonAlbumStatus() async {
    let service = FakeSearchService()
    service.artistSongsHandler = { _, _, _ in
      throw NSError(domain: "artist-songs", code: 1)
    }
    let viewModel = ArtistDetailViewModel(service: service, artist: makeArtist())

    await viewModel.load()

    XCTAssertTrue(viewModel.songLoadFailed)
    XCTAssertFalse(viewModel.albumLoadFailed)
    XCTAssertEqual(viewModel.songStatus, .error)
    XCTAssertEqual(viewModel.albumStatus, .idle)
  }

  func testAlbumFailureDoesNotPoisonSongStatus() async {
    let service = FakeSearchService()
    service.artistAlbumsHandler = { _, _, _ in
      throw NSError(domain: "artist-albums", code: 1)
    }
    let viewModel = ArtistDetailViewModel(service: service, artist: makeArtist())

    await viewModel.load()

    XCTAssertTrue(viewModel.albumLoadFailed)
    XCTAssertFalse(viewModel.songLoadFailed)
    XCTAssertEqual(viewModel.albumStatus, .error)
    XCTAssertEqual(viewModel.songStatus, .idle)
  }

  func testLoadStartsDetailSongsAndAlbumsConcurrently() async {
    let gate = ArtistRequestGate()
    let service = FakeSearchService()
    service.artistDetailHandler = { _, artist in
      guard await gate.waitForAll(expected: 3) else {
        throw NSError(domain: "artist-gate", code: 1)
      }
      return OnlineArtistDetail(
        raw: ["name": .string(artist.name), "desc": .string("简介")],
        fallbackSource: artist.source,
        fallback: artist
      )
    }
    service.artistSongsHandler = { source, _, page in
      guard await gate.waitForAll(expected: 3) else {
        throw NSError(domain: "artist-gate", code: 1)
      }
      return OnlineSearchResult(
        list: [previewSong("\(source)-song-\(page)", "晴天", "周杰伦")],
        allPage: 2,
        total: 40,
        limit: 20,
        source: source
      )
    }
    service.artistAlbumsHandler = { source, _, page in
      guard await gate.waitForAll(expected: 3) else {
        throw NSError(domain: "artist-gate", code: 1)
      }
      return OnlineSongListResult(
        list: [previewList("\(source)-album-\(page)", "叶惠美")],
        allPage: 2,
        total: 20,
        limit: 20,
        source: source
      )
    }
    let viewModel = ArtistDetailViewModel(service: service, artist: makeArtist())

    await viewModel.load()

    XCTAssertFalse(viewModel.detailLoadFailed)
    XCTAssertFalse(viewModel.songLoadFailed)
    XCTAssertFalse(viewModel.albumLoadFailed)
    XCTAssertEqual(viewModel.detail.name, "周杰伦")
    XCTAssertEqual(viewModel.songs.count, 1)
    XCTAssertEqual(viewModel.albums.count, 1)
  }
}

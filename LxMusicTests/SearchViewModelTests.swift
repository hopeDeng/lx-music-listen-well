import XCTest
@testable import LxMusic

private final class FakeSearchService: OnlineSearching {
  var searchHandler: (String, String, Int) async throws -> OnlineSearchResult
  var tipHandler: (String) async throws -> [String]
  var hotHandler: (String) async throws -> [String]
  var songListHandler: (String, String, Int) async throws -> OnlineSongListResult
  private let lock = NSLock()
  private var recordedSources: [String] = []

  var searchedSources: [String] {
    lock.lock()
    defer { lock.unlock() }
    return recordedSources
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
}

@MainActor
final class SearchViewModelTests: XCTestCase {
  private func makeViewModel(
    service: FakeSearchService = FakeSearchService(),
    defaults: UserDefaults = UserDefaults(suiteName: UUID().uuidString)!
  ) -> SearchViewModel {
    SearchViewModel(
      service: service,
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
}

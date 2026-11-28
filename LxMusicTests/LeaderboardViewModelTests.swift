import XCTest
@testable import LxMusic

private final class FakeBoardService: OnlineBoardProviding {
  var boardsHandler: (String) async throws -> OnlineBoardListResult
  var songsHandler: (String, String, Int) async throws -> OnlineSearchResult
  private(set) var boardsCalls: [String] = []
  private(set) var songsCalls: [(String, String, Int)] = []

  init() {
    boardsHandler = { source in
      OnlineBoardListResult(
        list: [OnlineBoard(raw: [
          "id": .string("\(source)-16"),
          "name": .string("热歌榜"),
          "bangid": .string("16"),
          "source": .string(source),
        ], fallbackSource: source)],
        source: source
      )
    }
    songsHandler = { source, bangid, page in
      OnlineSearchResult(
        list: [OnlineSong(raw: [
          "songmid": .string("\(bangid)-\(page)"),
          "name": .string("song"),
          "singer": .string("singer"),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 2,
        total: 60,
        limit: 30,
        source: source
      )
    }
  }

  func boards(source: String) async throws -> OnlineBoardListResult {
    boardsCalls.append(source)
    return try await boardsHandler(source)
  }

  func boardSongs(source: String, bangid: String, page: Int, limit: Int) async throws -> OnlineSearchResult {
    songsCalls.append((source, bangid, page))
    return try await songsHandler(source, bangid, page)
  }
}

@MainActor
final class LeaderboardViewModelTests: XCTestCase {
  func testLoadBoards() async {
    let service = FakeBoardService()
    let viewModel = LeaderboardViewModel(service: service)
    await viewModel.load()
    XCTAssertEqual(viewModel.boards.first?.name, "热歌榜")
    XCTAssertEqual(viewModel.source, "kw")
    XCTAssertEqual(service.boardsCalls, ["kw"])
  }

  func testSwitchSourceCachesBoards() async {
    let service = FakeBoardService()
    let viewModel = LeaderboardViewModel(service: service)
    await viewModel.load()
    await viewModel.selectSource("tx")
    XCTAssertEqual(viewModel.source, "tx")
    XCTAssertEqual(viewModel.boards.first?.id, "tx-16")
    XCTAssertEqual(service.boardsCalls, ["kw", "tx"])

    await viewModel.selectSource("kw")
    XCTAssertEqual(viewModel.boards.first?.id, "kw-16")
    XCTAssertEqual(service.boardsCalls, ["kw", "tx"])
  }

  func testBoardDetailPaginates() async {
    let service = FakeBoardService()
    let viewModel = BoardDetailViewModel(service: service, source: "kw", bangid: "16")
    await viewModel.load()
    XCTAssertEqual(viewModel.songs.map(\.id), ["16-1"])
    XCTAssertEqual(viewModel.allPage, 2)
    XCTAssertEqual(viewModel.listStatus, .idle)

    await viewModel.loadMore()
    XCTAssertEqual(viewModel.songs.map(\.id), ["16-1", "16-2"])
    XCTAssertEqual(service.songsCalls.map(\.2), [1, 2])
    XCTAssertEqual(viewModel.listStatus, .end)
  }

  func testBoardDetailFailure() async {
    let service = FakeBoardService()
    service.songsHandler = { _, _, _ in throw OnlineSourceError.invalidResponse }
    let viewModel = BoardDetailViewModel(service: service, source: "kw", bangid: "16")
    await viewModel.load()
    XCTAssertNotNil(viewModel.errorMessage)
  }

  func testBoardFailureSetsError() async {
    let service = FakeBoardService()
    service.boardsHandler = { _ in throw OnlineSourceError.invalidResponse }
    let viewModel = LeaderboardViewModel(service: service)
    await viewModel.load()
    XCTAssertNotNil(viewModel.errorMessage)
    XCTAssertTrue(viewModel.boards.isEmpty)
  }
}

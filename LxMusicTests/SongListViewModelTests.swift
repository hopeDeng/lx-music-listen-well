import XCTest
@testable import LxMusic

private final class FakeSongListService: OnlineSongListProviding {
  var detailHandler: (String, String, Int) async throws -> OnlineSongListDetail
  var tagsHandler: (String) async throws -> [OnlineTag]
  var hotTagHandler: (String) -> [OnlineTag] = { _ in [] }
  var byTagHandler: (String, String, Int) async throws -> OnlineSongListResult
  private(set) var detailCalls: [(String, Int)] = []
  private(set) var byTagCalls: [(String, String, Int)] = []

  init() {
    detailHandler = { source, id, page in
      OnlineSongListDetail(
        list: [OnlineSong(raw: [
          "songmid": .string("\(id)-\(page)"),
          "name": .string("song"),
          "singer": .string("singer"),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 2,
        total: 60,
        limit: 30,
        source: source,
        info: OnlineSongListInfo(raw: [
          "name": .string("夜航歌单"),
          "desc": .string("适合夜晚的歌"),
          "img": .string("https://i/cover.jpg"),
        ])
      )
    }
    tagsHandler = { source in
      [OnlineTag(raw: ["id": .string("1"), "name": .string("华语")], fallbackSource: source)]
    }
    byTagHandler = { source, tagId, page in
      OnlineSongListResult(
        list: [OnlineSongList(raw: [
          "id": .string("\(tagId)-\(page)"),
          "name": .string("list"),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 3,
        total: 60,
        limit: 20,
        source: source
      )
    }
  }

  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    try await byTagHandler(source, text, page)
  }
  func songListTags(source: String) async throws -> OnlineSongListTagInfo {
    OnlineSongListTagInfo(
      tags: try await tagsHandler(source),
      hotTag: hotTagHandler(source)
    )
  }
  func songListByTag(source: String, sortId: String, tagId: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    byTagCalls.append((tagId, sortId, page))
    return try await byTagHandler(source, tagId, page)
  }
  func songListDetail(source: String, id: String, page: Int, limit: Int) async throws -> OnlineSongListDetail {
    detailCalls.append((id, page))
    return try await detailHandler(source, id, page)
  }
}

@MainActor
final class SongListViewModelTests: XCTestCase {
  func testDetailLoadsAndPaginates() async {
    let service = FakeSongListService()
    let viewModel = SongListDetailViewModel(service: service, source: "tx", id: "l1")

    await viewModel.load()
    XCTAssertEqual(viewModel.songs.map(\.id), ["l1-1"])
    XCTAssertEqual(viewModel.allPage, 2)
    XCTAssertEqual(viewModel.total, 60)
    XCTAssertEqual(viewModel.info?.name, "夜航歌单")
    XCTAssertEqual(viewModel.info?.desc, "适合夜晚的歌")

    await viewModel.loadMore()
    XCTAssertEqual(viewModel.songs.map(\.id), ["l1-1", "l1-2"])
    XCTAssertEqual(viewModel.page, 2)
    XCTAssertEqual(service.detailCalls.map(\.1), [1, 2])
  }

  func testDetailFailureSetsError() async {
    let service = FakeSongListService()
    service.detailHandler = { _, _, _ in throw OnlineSourceError.invalidResponse }
    let viewModel = SongListDetailViewModel(service: service, source: "tx", id: "l1")
    await viewModel.load()
    XCTAssertNotNil(viewModel.errorMessage)
    XCTAssertTrue(viewModel.songs.isEmpty)
    XCTAssertEqual(viewModel.listStatus, .error)
    XCTAssertFalse(viewModel.hasDetail)
  }

  func testDetailLoadAllSongsFetchesEveryPage() async throws {
    let service = FakeSongListService()
    let viewModel = SongListDetailViewModel(service: service, source: "tx", id: "l1")
    let all = try await viewModel.loadAllSongs()
    XCTAssertEqual(all.map(\.id), ["l1-1", "l1-2"])
    XCTAssertEqual(service.detailCalls.map(\.1), [1, 2])
  }

  func testDetailLoadAllSongsReusesFullyLoadedList() async throws {
    let service = FakeSongListService()
    let viewModel = SongListDetailViewModel(service: service, source: "tx", id: "l1")
    await viewModel.load()
    await viewModel.loadMore()
    XCTAssertEqual(viewModel.listStatus, .end)
    XCTAssertTrue(viewModel.hasDetail)
    let all = try await viewModel.loadAllSongs()
    XCTAssertEqual(all.map(\.id), ["l1-1", "l1-2"])
    XCTAssertEqual(service.detailCalls.count, 2)
  }

  func testCategoryLoadsTagsAndFirstTag() async {
    let service = FakeSongListService()
    let viewModel = SongListCategoryViewModel(service: service, source: "kw")

    await viewModel.load()
    XCTAssertEqual(viewModel.tags.map(\.name), ["华语"])
    XCTAssertEqual(viewModel.selectedTagId, "1")
    XCTAssertEqual(viewModel.lists.first?.id, "1-1")
    XCTAssertEqual(service.byTagCalls.first?.1, "hot")
  }

  func testCategoryPagination() async {
    let service = FakeSongListService()
    let viewModel = SongListCategoryViewModel(service: service, source: "kw")
    await viewModel.load()
    await viewModel.loadMore()
    XCTAssertEqual(viewModel.page, 2)
    XCTAssertEqual(viewModel.lists.count, 2)
  }

  func testTagGroupsIncludeHotGroupFirst() async {
    let service = FakeSongListService()
    service.tagsHandler = { _ in [OnlineTag(raw: ["id": .string("1"), "name": .string("华语"), "parent_name": .string("语种")], fallbackSource: "kw")] }
    service.hotTagHandler = { _ in [OnlineTag(raw: ["id": .string("h1"), "name": .string("热门1")], fallbackSource: "kw")] }
    let vm = SongListCategoryViewModel(service: service, source: "kw", defaults: UserDefaults(suiteName: #file)!)
    await vm.load()
    XCTAssertEqual(vm.tagGroups.map(\.name), ["__hot__", "语种"])
    XCTAssertEqual(vm.tagGroups.first?.tags.map(\.id), ["h1"])
  }
}

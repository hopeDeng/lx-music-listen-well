import XCTest
@testable import LxMusic

private final class FakeCaller: MusicSDKCalling {
  private(set) var calls: [(String, String, String, [Any])] = []
  var handler: (String, String, String) throws -> String

  init(handler: @escaping (String, String, String) throws -> String) {
    self.handler = handler
  }

  func call(source: String, module: String, method: String, arguments: [Any]) async throws -> String {
    calls.append((source, module, method, arguments))
    return try handler(source, module, method)
  }
}

private func envelope(_ result: String) -> String {
  #"{"ok":true,"result":\#(result)}"#
}

final class OnlineSourceServiceTests: XCTestCase {
  func testSearchParsesSongsAndPaging() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "musicSearch")
      XCTAssertEqual(method, "search")
      return envelope(#"{"list":[{"songmid":"1","name":"A","singer":"B","source":"tx","interval":"03:00","albumName":"C","img":"https://i/1.jpg"}],"allPage":3,"total":90,"limit":30,"source":"tx"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.search(source: "tx", text: "周杰伦", page: 1, limit: 30)
    XCTAssertEqual(result.list.count, 1)
    XCTAssertEqual(result.list.first?.name, "A")
    XCTAssertEqual(result.list.first?.albumName, "C")
    XCTAssertEqual(result.allPage, 3)
    XCTAssertEqual(result.total, 90)
    XCTAssertEqual(result.source, "tx")
    XCTAssertEqual(caller.calls.first?.3[0] as? String, "周杰伦")
  }

  func testSearchUsesCache() async throws {
    var count = 0
    let caller = FakeCaller { _, _, _ in
      count += 1
      return envelope(#"{"list":[],"allPage":1,"total":0,"limit":30,"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    _ = try await service.search(source: "kw", text: "a", page: 1, limit: 30)
    _ = try await service.search(source: "kw", text: "a", page: 1, limit: 30)
    XCTAssertEqual(count, 1)
  }

  func testTipSearchUsesKW() async throws {
    let caller = FakeCaller { source, module, method in
      XCTAssertEqual(source, "kw")
      XCTAssertEqual(module, "tipSearch")
      XCTAssertEqual(method, "search")
      return envelope(#"["a","b"]"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let tips = try await service.tipSearch(keyword: "x")
    XCTAssertEqual(tips, ["a", "b"])
  }

  func testHotSearchParsesList() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "hotSearch")
      XCTAssertEqual(method, "getList")
      return envelope(#"{"source":"kw","list":["x","y"]}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let hot = try await service.hotSearch(source: "kw")
    XCTAssertEqual(hot, ["x", "y"])
  }

  func testBoardsParse() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "leaderboard")
      XCTAssertEqual(method, "getBoards")
      return envelope(#"{"list":[{"id":"16","name":"热歌榜","bangid":"16"}],"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.boards(source: "kw")
    XCTAssertEqual(result.list.first?.bangid, "16")
    XCTAssertEqual(result.list.first?.name, "热歌榜")
  }

  func testBoardSongsComputesAllPage() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "leaderboard")
      XCTAssertEqual(method, "getList")
      return envelope(#"{"list":[{"songmid":"9","name":"S","singer":"G","source":"kw"}],"total":120,"limit":30,"page":2,"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.boardSongs(source: "kw", bangid: "16", page: 2)
    XCTAssertEqual(result.allPage, 4)
    XCTAssertEqual(result.list.first?.id, "9")
  }

  func testSongListSearchParsesLists() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "songList")
      XCTAssertEqual(method, "search")
      return envelope(#"{"list":[{"id":"l1","name":"歌单","author":"up","img":"https://i/l.jpg","total":12,"play_count":"3.1万","source":"tx"}],"limit":20,"total":40,"source":"tx"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.songListSearch(source: "tx", text: "华语", page: 1, limit: 20)
    XCTAssertEqual(result.list.first?.name, "歌单")
    XCTAssertEqual(result.list.first?.playCount, "3.1万")
    XCTAssertEqual(result.allPage, 2)
  }

  func testSongListDetailParsesSongs() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "songList")
      XCTAssertEqual(method, "getListDetail")
      return envelope(#"{"list":[{"songmid":"7","name":"D","singer":"E","source":"wy"}],"total":1,"limit":1000,"page":1,"source":"wy"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.songListDetail(source: "wy", id: "l1", page: 1)
    XCTAssertEqual(result.list.first?.id, "7")
  }

  func testSongListTagsFlattensGroups() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "songList")
      XCTAssertEqual(method, "getTags")
      return envelope(#"{"tags":[{"name":"语种","list":[{"id":"1","name":"华语"},{"id":"2","name":"欧美"}]},{"id":"9","name":"其它"}],"hotTag":[],"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let tags = try await service.songListTags(source: "kw")
    XCTAssertEqual(tags.map(\.name), ["华语", "欧美", "其它"])
  }

  func testJavascriptErrorPropagates() async throws {
    let caller = FakeCaller { _, _, _ in
      #"{"ok":false,"error":"boom"}"#
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    do {
      _ = try await service.hotSearch(source: "kw")
      XCTFail("expected error")
    } catch OnlineSourceError.javascript(let message) {
      XCTAssertEqual(message, "boom")
    }
  }
}

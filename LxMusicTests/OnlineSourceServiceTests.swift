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

  func testFailureResponseIsNotCached() async throws {
    var responses = [
      #"{"ok":false,"error":"boom"}"#,
      envelope(#"{"list":[{"songmid":"1","name":"A","singer":"B","source":"kw"}],"allPage":1,"total":1,"limit":30,"source":"kw"}"#),
    ]
    let caller = FakeCaller { _, _, _ in responses.removeFirst() }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))

    do {
      _ = try await service.search(source: "kw", text: "a", page: 1, limit: 30)
      XCTFail("expected javascript error")
    } catch {
      XCTAssertEqual(error.localizedDescription, "在线源返回错误：boom")
    }

    let result = try await service.search(source: "kw", text: "a", page: 1, limit: 30)
    XCTAssertEqual(result.list.first?.name, "A")
    XCTAssertEqual(caller.calls.count, 2)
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
      return envelope(#"{"list":[{"songmid":"7","name":"D","singer":"E","source":"wy"}],"total":1,"limit":1000,"page":1,"source":"wy","info":{"name":"夜航","img":"https://i/c.jpg","desc":"台上解语花<br>台下解当家 &amp; 幸识得君","author":"DJ","play_count":"12万"}}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.songListDetail(source: "wy", id: "l1", page: 1)
    XCTAssertEqual(result.list.first?.id, "7")
    XCTAssertEqual(result.info?.name, "夜航")
    XCTAssertEqual(result.info?.img, "https://i/c.jpg")
    XCTAssertEqual(result.info?.desc, "台上解语花\n台下解当家 & 幸识得君")
    XCTAssertEqual(result.info?.playCount, "12万")
  }

  func testSongListDetailWithoutInfo() async throws {
    let caller = FakeCaller { _, _, _ in
      envelope(#"{"list":[],"total":0,"limit":1000,"page":1,"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.songListDetail(source: "kw", id: "l1", page: 1)
    XCTAssertNil(result.info)
    XCTAssertEqual(result.total, 0)
  }

  func testSongListTagsFlattensGroups() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "songList")
      XCTAssertEqual(method, "getTags")
      return envelope(#"{"tags":[{"name":"语种","list":[{"id":"1","name":"华语"},{"id":"2","name":"欧美"}]},{"id":"9","name":"其它"}],"hotTag":[],"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let info = try await service.songListTags(source: "kw")
    XCTAssertEqual(info.tags.map(\.name), ["华语", "欧美", "其它"])
    XCTAssertTrue(info.hotTag.isEmpty)
  }

  func testSongListTagsIncludesHotTag() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "songList")
      XCTAssertEqual(method, "getTags")
      return envelope(#"{"tags":[{"name":"语种","list":[{"id":"1","name":"华语"}]}],"hotTag":[{"id":"h1","name":"热门1"},{"id":"h2","name":"热门2"}],"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let info = try await service.songListTags(source: "kw")
    XCTAssertEqual(info.tags.map(\.name), ["华语"])
    XCTAssertEqual(info.hotTag.map(\.name), ["热门1", "热门2"])
  }

  func testCommentsInvokeHotEndpoint() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "comment")
      XCTAssertEqual(method, "getHotComment")
      return envelope(#"{"comments":[{"id":"c1","text":"好听","userName":"A","likedCount":3}],"total":25,"page":1,"maxPage":2,"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let song = MusicInfo(
      id: "s1",
      name: "N",
      singer: "S",
      source: "kw",
      meta: ["songmid": .string("123")]
    )
    let result = try await service.comments(source: "kw", song: song, page: 1, hot: true)
    XCTAssertEqual(result.comments.map(\.id), ["c1"])
    XCTAssertEqual(result.total, 25)
    XCTAssertEqual(result.page, 1)
    XCTAssertTrue(result.hasMore)

    let call = try XCTUnwrap(caller.calls.first)
    XCTAssertEqual(call.0, "kw")
    XCTAssertEqual(call.1, "comment")
    XCTAssertEqual(call.2, "getHotComment")
    let argument = try XCTUnwrap(call.3.first as? [String: Any])
    XCTAssertEqual(argument["songmid"] as? String, "123")
    XCTAssertEqual(call.3[1] as? Int, 1)
    XCTAssertEqual(call.3[2] as? Int, 15)
  }

  func testCommentsLatestEndpointReportsNoMore() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "comment")
      XCTAssertEqual(method, "getComment")
      return envelope(#"{"comments":[],"total":0,"page":1,"maxPage":1}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let song = MusicInfo(id: "s1", name: "N", singer: "S", source: "kw")
    let result = try await service.comments(source: "kw", song: song, page: 1, hot: false)
    XCTAssertTrue(result.comments.isEmpty)
    XCTAssertFalse(result.hasMore)
  }

  func testCommentsAreNotCached() async throws {
    var count = 0
    let caller = FakeCaller { _, _, _ in
      count += 1
      return envelope(#"{"comments":[],"total":0,"page":1,"maxPage":1}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let song = MusicInfo(id: "s1", name: "N", singer: "S", source: "kw")
    _ = try await service.comments(source: "kw", song: song, page: 1, hot: false)
    _ = try await service.comments(source: "kw", song: song, page: 1, hot: false)
    XCTAssertEqual(count, 2)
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

  func testArtistSearchParsesAndCaches() async throws {
    var count = 0
    let caller = FakeCaller { source, module, method in
      XCTAssertEqual(source, "tx")
      XCTAssertEqual(module, "artist")
      XCTAssertEqual(method, "search")
      count += 1
      return envelope(#"{"list":[{"id":"tx-artist","name":"周杰伦","img":"https://i/a.jpg","source":"tx","infos":[{"label":"地区","value":"中国台湾"}]}],"allPage":3,"total":60,"limit":20,"source":"tx"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.artistSearch(source: "tx", text: "周杰伦", page: 1, limit: 20)
    XCTAssertEqual(result.list.first?.name, "周杰伦")
    XCTAssertEqual(result.list.first?.source, "tx")
    XCTAssertEqual(result.list.first?.infos.first?.label, "地区")
    XCTAssertEqual(result.allPage, 3)
    XCTAssertEqual(result.total, 60)
    _ = try await service.artistSearch(source: "tx", text: "周杰伦", page: 1, limit: 20)
    XCTAssertEqual(count, 1)
    let arguments = try XCTUnwrap(caller.calls.first?.3)
    XCTAssertEqual(arguments[0] as? String, "周杰伦")
    XCTAssertEqual(arguments[1] as? Int, 1)
    XCTAssertEqual(arguments[2] as? Int, 20)
  }

  func testArtistDetailSongsAndAlbumsCallArtistModule() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "artist")
      switch method {
      case "detail":
        return envelope(#"{"id":"tx-artist","name":"周杰伦","img":"https://i/a.jpg","desc":"简介","infos":[{"label":"歌曲数","value":"407"}],"source":"tx"}"#)
      case "songs":
        return envelope(#"{"list":[{"songmid":"tx-song","name":"晴天","singer":"周杰伦","source":"tx"}],"allPage":2,"total":40,"limit":20,"source":"tx"}"#)
      case "albums":
        return envelope(#"{"list":[{"id":"tx-album","name":"叶惠美","author":"周杰伦","img":"https://i/album.jpg","source":"tx"}],"allPage":1,"total":10,"limit":20,"source":"tx"}"#)
      default:
        XCTFail("unexpected artist method \(method)")
        return envelope("{}")
      }
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let artist = OnlineArtist(id: "tx-artist", name: "周杰伦", img: "https://i/a.jpg", desc: nil, infos: [], source: "tx", raw: [:])

    let detail = try await service.artistDetail(source: "tx", artist: artist)
    XCTAssertEqual(detail.name, "周杰伦")
    XCTAssertEqual(detail.desc, "简介")
    XCTAssertEqual(detail.infos.map(\.value), ["407"])

    let songs = try await service.artistSongs(source: "tx", artist: artist, page: 2, limit: 20)
    XCTAssertEqual(songs.list.first?.name, "晴天")
    XCTAssertEqual(songs.allPage, 2)

    let albums = try await service.artistAlbums(source: "tx", artist: artist, page: 1, limit: 20)
    XCTAssertEqual(albums.list.first?.name, "叶惠美")
    XCTAssertEqual(albums.list.first?.id, "tx-album")

    XCTAssertEqual(caller.calls.map(\.2), ["detail", "songs", "albums"])
    let detailArgument = try XCTUnwrap(caller.calls[0].3.first as? [String: Any])
    XCTAssertEqual(detailArgument["id"] as? String, "tx-artist")
    XCTAssertEqual(caller.calls[1].3[1] as? Int, 2)
  }

  func testArtistAlbumSongsCallsArtistModule() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "artist")
      XCTAssertEqual(method, "albumSongs")
      return envelope(#"{"list":[{"songmid":"tx-album-song","name":"晴天","singer":"周杰伦","source":"tx","albumName":"叶惠美","albumId":"tx-album"}],"allPage":1,"total":1,"limit":20,"source":"tx"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let artist = OnlineArtist(id: "tx-artist", name: "周杰伦", img: nil, desc: nil, infos: [], source: "tx", raw: [:])
    let album = OnlineSongList(raw: [
      "id": .string("tx-album"),
      "name": .string("叶惠美"),
      "source": .string("tx"),
    ], fallbackSource: "tx")

    let result = try await service.artistAlbumSongs(
      source: "tx",
      artist: artist,
      album: album,
      page: 1,
      limit: 20
    )

    XCTAssertEqual(result.list.first?.name, "晴天")
    XCTAssertEqual(result.list.first?.albumName, "叶惠美")
    let arguments = try XCTUnwrap(caller.calls.first?.3)
    let albumArgument = try XCTUnwrap(arguments[1] as? [String: Any])
    XCTAssertEqual(albumArgument["id"] as? String, "tx-album")
    XCTAssertEqual(arguments[2] as? Int, 1)
    XCTAssertEqual(arguments[3] as? Int, 20)
  }
}

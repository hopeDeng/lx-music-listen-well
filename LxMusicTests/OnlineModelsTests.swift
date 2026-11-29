import XCTest
@testable import LxMusic

final class OnlineModelsTests: XCTestCase {
  func testJSONValueDecodesNestedStructures() throws {
    let json = #"{"name":"song","types":[{"type":"128k"}],"extra":{"a":1},"ok":true,"none":null}"#
    let value = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
    XCTAssertEqual(value.objectValue?["name"]?.stringValue, "song")
    XCTAssertEqual(value.objectValue?["types"]?.arrayValue?.first?.objectValue?["type"]?.stringValue, "128k")
    XCTAssertEqual(value.objectValue?["extra"]?.objectValue?["a"]?.intValue, 1)
    XCTAssertEqual(value.objectValue?["ok"]?.boolValue, true)
    XCTAssertEqual(value.objectValue?["none"], .null)
  }

  func testJSONValueRoundTrip() throws {
    let original = JSONValue.object([
      "a": .array([.string("x"), .number(2)]),
      "b": .null,
    ])
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(JSONValue.self, from: data)
    XCTAssertEqual(decoded, original)
  }

  func testOnlineSongMapsToMusicInfo() {
    let raw: [String: JSONValue] = [
      "songmid": .string("mid-1"),
      "name": .string("夜曲"),
      "singer": .string("周杰伦"),
      "source": .string("tx"),
      "interval": .string("03:05"),
      "albumName": .string("十一月的萧邦"),
      "img": .string("https://img.test/cover.jpg"),
      "hash": .string(""),
    ]
    let song = OnlineSong(raw: raw, fallbackSource: "tx")
    XCTAssertEqual(song.id, "mid-1")
    XCTAssertEqual(song.albumName, "十一月的萧邦")
    XCTAssertEqual(song.picUrl, "https://img.test/cover.jpg")

    let music = MusicInfo(onlineSong: song)
    XCTAssertEqual(music.id, "mid-1")
    XCTAssertEqual(music.name, "夜曲")
    XCTAssertEqual(music.singer, "周杰伦")
    XCTAssertEqual(music.source, "tx")
    XCTAssertEqual(music.interval, "03:05")
    XCTAssertEqual(music.albumName, "十一月的萧邦")
    XCTAssertEqual(music.picUrl, "https://img.test/cover.jpg")
    XCTAssertEqual(music.meta["songmid"], .string("mid-1"))
    XCTAssertEqual(music.jsonObject["albumName"] as? String, "十一月的萧邦")
  }

  func testOnlineSongIgnoresNullImgAndUsesPicUrl() {
    let raw: [String: JSONValue] = [
      "songmid": .string("mid-null"),
      "name": .string("song"),
      "singer": .string("singer"),
      "source": .string("kw"),
      "img": .null,
      "picUrl": .string("https://img.test/pic-url.jpg"),
    ]
    let song = OnlineSong(raw: raw, fallbackSource: "kw")
    XCTAssertEqual(song.picUrl, "https://img.test/pic-url.jpg")
  }

  func testOnlineSongFallsBackToPicThenCover() {
    let picRaw: [String: JSONValue] = [
      "songmid": .string("mid-pic"),
      "name": .string("song"),
      "singer": .string("singer"),
      "source": .string("kg"),
      "img": .null,
      "picUrl": .null,
      "pic": .string("https://img.test/pic.jpg"),
      "cover": .string("https://img.test/cover.jpg"),
    ]
    XCTAssertEqual(
      OnlineSong(raw: picRaw, fallbackSource: "kg").picUrl,
      "https://img.test/pic.jpg"
    )

    let coverRaw: [String: JSONValue] = [
      "songmid": .string("mid-cover"),
      "name": .string("song"),
      "singer": .string("singer"),
      "source": .string("kg"),
      "img": .null,
      "cover": .string("https://img.test/cover.jpg"),
    ]
    XCTAssertEqual(
      OnlineSong(raw: coverRaw, fallbackSource: "kg").picUrl,
      "https://img.test/cover.jpg"
    )
  }

  func testOnlineSongFallsBackToHash() {
    let raw: [String: JSONValue] = [
      "hash": .string("HASH1"),
      "name": .string("song"),
      "singer": .string("singer"),
      "source": .string("kg"),
    ]
    let song = OnlineSong(raw: raw, fallbackSource: "kg")
    XCTAssertEqual(song.id, "HASH1")
    XCTAssertNil(song.albumName)
    XCTAssertNil(song.picUrl)
  }

  func testOnlineSongListParsesFields() {
    let raw: [String: JSONValue] = [
      "id": .string("list-1"),
      "name": .string("华语流行"),
      "author": .string("官方"),
      "img": .string("https://img.test/list.jpg"),
      "total": .number(50),
      "playCount": .string("1.2万"),
      "source": .string("wy"),
    ]
    let list = OnlineSongList(raw: raw, fallbackSource: "wy")
    XCTAssertEqual(list.id, "list-1")
    XCTAssertEqual(list.name, "华语流行")
    XCTAssertEqual(list.author, "官方")
    XCTAssertEqual(list.img, "https://img.test/list.jpg")
    XCTAssertEqual(list.total, 50)
    XCTAssertEqual(list.playCount, "1.2万")
  }

  func testOnlineBoardParsesFields() {
    let raw: [String: JSONValue] = [
      "id": .string("16"),
      "name": .string("飙升榜"),
      "bangid": .string("16"),
      "source": .string("kw"),
    ]
    let board = OnlineBoard(raw: raw, fallbackSource: "kw")
    XCTAssertEqual(board.id, "kw-16")
    XCTAssertEqual(board.name, "飙升榜")
    XCTAssertEqual(board.bangid, "16")
  }

  func testOnlineArtistParsesFieldsAndInfos() {
    let raw: [String: JSONValue] = [
      "id": .string("tx-artist"),
      "name": .string("周杰伦"),
      "img": .string("https://img.test/artist.jpg"),
      "desc": .string("华语歌手"),
      "source": .string("tx"),
      "infos": .array([
        .object(["label": .string("地区"), "value": .string("中国台湾")]),
        .object(["label": .string("空"), "value": .null]),
      ]),
    ]
    let artist = OnlineArtist(raw: raw, fallbackSource: "kw")
    XCTAssertEqual(artist.id, "tx-artist")
    XCTAssertEqual(artist.name, "周杰伦")
    XCTAssertEqual(artist.img, "https://img.test/artist.jpg")
    XCTAssertEqual(artist.desc, "华语歌手")
    XCTAssertEqual(artist.source, "tx")
    XCTAssertEqual(artist.infos.map(\.label), ["地区"])
    XCTAssertEqual(artist.infos.first?.value, "中国台湾")
    XCTAssertEqual(artist.legacyObject["id"] as? String, "tx-artist")
    XCTAssertEqual(artist.legacyObject["name"] as? String, "周杰伦")
  }

  func testOnlineArtistDetailFallsBackFromSearchItem() {
    let raw: [String: JSONValue] = [
      "name": .string("薛之谦"),
      "img": .string("https://img.test/artist.jpg"),
    ]
    let detail = OnlineArtistDetail(raw: raw, fallbackSource: "kg", fallback: OnlineArtist(
      id: "kg-1",
      name: "薛之谦",
      img: nil,
      desc: nil,
      infos: [],
      source: "kg",
      raw: [:]
    ))
    XCTAssertEqual(detail.id, "kg-1")
    XCTAssertEqual(detail.name, "薛之谦")
    XCTAssertEqual(detail.img, "https://img.test/artist.jpg")
    XCTAssertEqual(detail.source, "kg")
  }

  func testOnlineArtistDetailUsesDescriptionOnlyOnce() {
    let raw: [String: JSONValue] = [
      "name": .string("周杰伦"),
      "desc": .string("华语流行音乐歌手"),
      "infos": .array([
        .object(["label": .string("简介"), "value": .string("华语流行音乐歌手")]),
        .object(["label": .string("地区"), "value": .string("中国台湾")]),
      ]),
    ]
    let detail = OnlineArtistDetail(raw: raw, fallbackSource: "wy")
    XCTAssertEqual(detail.desc, "华语流行音乐歌手")
    XCTAssertEqual(detail.infos.map(\.label), ["地区"])
  }
}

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
}

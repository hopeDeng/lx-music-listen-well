import XCTest
@testable import LxMusic

final class SourceModelsTests: XCTestCase {
  func testDecodesInitInfo() throws {
    let json = """
    {"sources":{"kw":{"type":"music","actions":["musicUrl"],"qualitys":["128k"]}}}
    """
    let info = try JSONDecoder().decode(InitInfo.self, from: Data(json.utf8))
    XCTAssertEqual(info.sources["kw"]?.qualitys, ["128k"])
  }

  func testMusicInfoJSONObjectContainsMeta() throws {
    let json = """
    {
      "id": "1",
      "name": "song",
      "singer": "artist",
      "source": "kw",
      "interval": "03:00",
      "meta": {"songmid": "abc", "hash": "def"}
    }
    """
    let music = try JSONDecoder().decode(MusicInfo.self, from: Data(json.utf8))
    let object = music.jsonObject
    XCTAssertEqual(object["name"] as? String, "song")
    let meta = object["meta"] as? [String: Any]
    XCTAssertEqual(meta?["hash"] as? String, "def")
  }

  func testLegacyObjectFlattensMetaForUserApi() throws {
    let json = """
    {
      "id": "kw_1",
      "name": "song",
      "singer": "artist",
      "source": "kw",
      "interval": "03:00",
      "meta": {
        "songmid": "abc",
        "hash": "def",
        "albumId": "9",
        "types": [{"type": "128k", "size": "1M"}],
        "_types": {"128k": {"size": "1M"}},
        "typeUrl": {},
        "img": null
      }
    }
    """
    let music = try JSONDecoder().decode(MusicInfo.self, from: Data(json.utf8))
    let object = music.legacyObject
    XCTAssertEqual(object["songmid"] as? String, "abc")
    XCTAssertEqual(object["hash"] as? String, "def")
    XCTAssertEqual(object["albumId"] as? String, "9")
    XCTAssertNil(object["meta"])
    XCTAssertNotNil(object["types"] as? [[String: Any]])
    XCTAssertNotNil(object["_types"] as? [String: Any])
    XCTAssertNotNil(object["typeUrl"] as? [String: Any])
    XCTAssertEqual(object["img"] as? String, "")
  }

  func testLegacyObjectFallsBackToIDAndDefaults() {
    let music = MusicInfo(id: "kw_123", name: "song", singer: "artist", source: "kw")
    let object = music.legacyObject
    XCTAssertEqual(object["songmid"] as? String, "kw_123")
    XCTAssertEqual(object["songId"] as? String, "kw_123")
    XCTAssertEqual(object["albumName"] as? String, "")
    XCTAssertEqual(object["img"] as? String, "")
    XCTAssertEqual(object["interval"] as? String, "00:00")
  }
}

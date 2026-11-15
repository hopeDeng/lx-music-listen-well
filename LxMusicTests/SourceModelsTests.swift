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
}

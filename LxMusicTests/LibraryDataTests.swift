import XCTest
@testable import LxMusic

final class LibraryDataTests: XCTestCase {
  func testBundledSampleSongsCanBeDecoded() throws {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/sample_songs.json")
    let data = try Data(contentsOf: url)
    let songs = try JSONDecoder().decode([MusicInfo].self, from: data)
    XCTAssertFalse(songs.isEmpty)
    XCTAssertFalse(songs[0].source.isEmpty)
  }

  func testBundledDefaultScriptExists() throws {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/default-source.js")
    let script = try String(contentsOf: url, encoding: .utf8)
    XCTAssertTrue(script.contains("globalThis.lx"))
  }
}

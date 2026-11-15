import XCTest
@testable import LxMusic

final class LyricParserTests: XCTestCase {
  func testParsesTimedLines() {
    let lyric = LyricParser.parse(lyric: """
    [ti:test]
    [00:01.00]hello
    [00:03.50]world
    """)
    XCTAssertEqual(lyric.lines.count, 2)
    XCTAssertEqual(lyric.lines[0].time, 1.0, accuracy: 0.001)
    XCTAssertEqual(lyric.lines[0].text, "hello")
    XCTAssertEqual(lyric.lines[1].time, 3.5, accuracy: 0.001)
  }

  func testExpandsMultipleTimestamps() {
    let lyric = LyricParser.parse(lyric: "[00:01.00][00:05.00]chorus")
    XCTAssertEqual(lyric.lines.map(\.text), ["chorus", "chorus"])
    XCTAssertEqual(lyric.lines.map(\.time), [1.0, 5.0])
  }

  func testMergesTranslation() {
    let lyric = LyricParser.parse(
      lyric: "[00:01.00]hello\n[00:03.00]world",
      translation: "[00:01.00]你好\n[00:03.00]世界"
    )
    XCTAssertEqual(lyric.lines[0].translation, "你好")
    XCTAssertEqual(lyric.lines[1].translation, "世界")
  }

  func testMillisecondsPrecision() {
    let lyric = LyricParser.parse(lyric: "[00:01.5]half\n[00:02.25]quarter\n[00:03.125]eighth")
    XCTAssertEqual(lyric.lines[0].time, 1.5, accuracy: 0.001)
    XCTAssertEqual(lyric.lines[1].time, 2.25, accuracy: 0.001)
    XCTAssertEqual(lyric.lines[2].time, 3.125, accuracy: 0.001)
  }

  func testIgnoresEmptyAndMetadataLines() {
    let lyric = LyricParser.parse(lyric: "[ar:artist]\n\n[offset:0]\n[00:01.00]\n[00:02.00]text")
    XCTAssertEqual(lyric.lines.count, 1)
    XCTAssertEqual(lyric.lines[0].text, "text")
  }

  func testEmptyInput() {
    XCTAssertTrue(LyricParser.parse(lyric: "").lines.isEmpty)
    XCTAssertTrue(LyricParser.parse(lyric: "no timestamps here").lines.isEmpty)
  }

  func testSortsLinesByTime() {
    let lyric = LyricParser.parse(lyric: "[00:05.00]b\n[00:01.00]a")
    XCTAssertEqual(lyric.lines.map(\.text), ["a", "b"])
  }

  func testPlainTextFallsBackToUntimedLines() {
    let lyric = LyricParser.parse(lyric: "first\nsecond")
    XCTAssertEqual(lyric.plainText, "first\nsecond")
  }
}

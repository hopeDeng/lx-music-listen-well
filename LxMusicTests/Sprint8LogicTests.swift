import XCTest
@testable import LxMusic

final class Sprint8LogicTests: XCTestCase {
  func testFormatNameReplacesSingerFirstThenNameOnce() {
    XCTAssertEqual(
      MusicNameFormatter.format("歌手 - 歌名", name: "晴天", singer: "周杰伦"),
      "周杰伦 - 晴天"
    )
    XCTAssertEqual(
      MusicNameFormatter.format("歌名（歌手）", name: "A歌名B", singer: "X歌手Y"),
      "A歌名B（X歌手Y）" // 先替换歌手→X歌手Y，再替换首个「歌名」→A歌名B
    )
  }
  func testFormatNameNoSingerUsesName() {
    let song = MusicInfo(id: "s1", name: "晴天", singer: "", source: "kw")
    XCTAssertEqual(MusicNameFormatter.title(template: "歌手 - 歌名", song: song), "晴天")
  }
  func testFormatNameNoIDEmpty() {
    let song = MusicInfo(id: "", name: "晴天", singer: "周杰伦", source: "kw")
    XCTAssertEqual(MusicNameFormatter.title(template: "歌名 - 歌手", song: song), "")
  }
  func testThemeDecisionAutoDarkForcesBlack() {
    XCTAssertEqual(ThemeDecision.resolvedID(requested: "green", autoTheme: true, systemDark: true), "black")
    XCTAssertEqual(ThemeDecision.resolvedID(requested: "green", autoTheme: true, systemDark: false), "green")
    XCTAssertEqual(ThemeDecision.resolvedID(requested: "blue", autoTheme: false, systemDark: true), "blue")
  }
  func testThemeDecisionHideBgDark() {
    XCTAssertTrue(ThemeDecision.hideBackgroundImage(isDarkTheme: true, hideBgDark: true))
    XCTAssertFalse(ThemeDecision.hideBackgroundImage(isDarkTheme: true, hideBgDark: false))
    XCTAssertFalse(ThemeDecision.hideBackgroundImage(isDarkTheme: false, hideBgDark: true))
  }
  func testTagInfoContainerEquatable() {
    let tag = OnlineTag(raw: ["id": .string("t1"), "name": .string("热门1")], fallbackSource: "kw")
    let info = OnlineSongListTagInfo(tags: [], hotTag: [tag])
    XCTAssertEqual(info.hotTag.map(\.name), ["热门1"])
    XCTAssertTrue(info.tags.isEmpty)
  }
}

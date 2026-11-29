import XCTest
@testable import LxMusic

@MainActor
final class LxI18nTests: XCTestCase {
  func testLookupZH() {
    let i18n = LxI18n(langId: "zh-cn")
    XCTAssertEqual(i18n.t("cancel"), "取消")
    XCTAssertEqual(i18n.t("back"), "返回")
    XCTAssertEqual(i18n.t("done"), "完成")
  }

  func testInterpolation() {
    let i18n = LxI18n(langId: "zh-cn")
    let s = i18n.t("change_position_music_title", ["name": "晴天"])
    XCTAssertTrue(s.contains("晴天"))
  }

  func testFallbackToKey() {
    let i18n = LxI18n(langId: "zh-cn")
    XCTAssertEqual(i18n.t("__not_exist__"), "__not_exist__")
  }

  func testEN() {
    let i18n = LxI18n(langId: "en-us")
    XCTAssertFalse(i18n.t("cancel").isEmpty)
  }

  func testArtistTypeLocalization() {
    XCTAssertEqual(LxI18n(langId: "zh-cn").t("search_type_artist"), "艺人")
    XCTAssertEqual(LxI18n(langId: "zh-tw").t("search_type_artist"), "藝人")
    XCTAssertEqual(LxI18n(langId: "en-us").t("search_type_artist"), "Artist")
  }
}
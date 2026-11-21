import XCTest
@testable import LxMusic

final class LxThemeModelTests: XCTestCase {
  func testParseRGB() {
    let c = LxColorParser.parse("rgb(77, 175, 124)")
    XCTAssertEqual(c?.red ?? 0, 77/255, accuracy: 0.001)
    XCTAssertEqual(c?.green ?? 0, 175/255, accuracy: 0.001)
    XCTAssertEqual(c?.blue ?? 0, 124/255, accuracy: 0.001)
    XCTAssertEqual(c?.alpha ?? 0, 1, accuracy: 0.001)
  }

  func testParseRGBA() {
    let c = LxColorParser.parse("rgba(69, 158, 112, 0.90)")
    XCTAssertEqual(c?.alpha ?? 0, 0.9, accuracy: 0.001)
  }

  func testParseHex() {
    let c = LxColorParser.parse("#4baed5")
    XCTAssertEqual(c?.red ?? 0, 0x4b/255, accuracy: 0.001)
    XCTAssertEqual(c?.blue ?? 0, 0xd5/255, accuracy: 0.001)
  }

  func testActiveThemeDerivesSemanticTokens() throws {
    let url = Bundle.main.url(forResource: "themes", withExtension: "json")!
    let themes = try JSONDecoder().decode([LxRawTheme].self, from: Data(contentsOf: url))
    let green = themes.first { $0.id == "green" }!
    let active = LxActiveTheme(raw: green)
    // c-font = c-850, c-font-label = c-450
    XCTAssertEqual(active.color("c-font"), active.color("c-850"))
    XCTAssertEqual(active.color("c-font-label"), active.color("c-450"))
    // c-content-background = c-primary-light-1000
    XCTAssertEqual(active.color("c-content-background"), active.color("c-primary-light-1000"))
    XCTAssertNotNil(active.color("c-primary"))
  }

  func testExtInfoVarResolution() throws {
    let url = Bundle.main.url(forResource: "themes", withExtension: "json")!
    let themes = try JSONDecoder().decode([LxRawTheme].self, from: Data(contentsOf: url))
    let green = themes.first { $0.id == "green" }!
    let active = LxActiveTheme(raw: green)
    // c-badge-primary = var(c-primary)
    XCTAssertEqual(active.color("c-badge-primary"), active.color("c-primary"))
  }

  func testActiveThemeExposesBgImageName() throws {
    let url = Bundle.main.url(forResource: "themes", withExtension: "json")!
    let themes = try JSONDecoder().decode([LxRawTheme].self, from: Data(contentsOf: url))
    let black = themes.first { $0.id == "black" }!
    XCTAssertEqual(LxActiveTheme(raw: black).bgImageName, "landingMoon.png")
    let green = themes.first { $0.id == "green" }!
    XCTAssertNil(LxActiveTheme(raw: green).bgImageName)
  }
}

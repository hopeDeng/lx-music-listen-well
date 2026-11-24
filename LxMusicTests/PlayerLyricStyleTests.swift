import XCTest

final class PlayerLyricStyleTests: XCTestCase {
  private func source(_ file: String) -> String {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    return try! String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
  }

  func testLyricDetailViewUsesThemeTokens() {
    let s = source("LxMusic/Features/Player/LyricDetailView.swift")
    XCTAssertTrue(s.contains("@EnvironmentObject private var themeManager: LxThemeManager"))
    XCTAssertFalse(s.contains("Color(hex: 0x241640)"))
    XCTAssertFalse(s.contains("Color(hex: 0x101020)"))
    XCTAssertFalse(s.contains("foregroundColor(.white)"))
    XCTAssertFalse(s.contains("Color.white.opacity"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-primary\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-app-background\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-font\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-font-label\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-content-background\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-border-background\")"))
  }

  func testNowPlayingStageSpacingAndDiscOffset() {
    let s = source("LxMusic/Features/Player/NowPlayingView.swift")
    XCTAssertTrue(s.contains(".padding(.top, 12)"))
    XCTAssertTrue(s.contains("Spacer(minLength: 20)"))
    XCTAssertFalse(s.contains("Spacer(minLength: 10)"))
    XCTAssertFalse(s.contains("Spacer(minLength: 8)"))
  }

  func testLyricViewUsesFadeMaskAndLargerActiveFont() {
    let s = source("LxMusic/Features/Player/LyricView.swift")
    XCTAssertTrue(s.contains("LinearGradient("))
    XCTAssertTrue(s.contains("location: 0.3"))
    XCTAssertTrue(s.contains("location: 0.7"))
    XCTAssertTrue(s.contains(".mask(fadeMask)"))
    XCTAssertTrue(s.contains("fontSize + 2"))
  }
}

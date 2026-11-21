import XCTest
@testable import LxMusic

@MainActor
final class LxScreenBackgroundTests: XCTestCase {
  private func source(_ relative: String) -> String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent(relative)
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  func testBackgroundWiresHideBgDarkDecision() {
    let bg = source("LxMusic/DesignSystem/LxScreenBackground.swift")
    XCTAssertTrue(bg.contains("ThemeDecision.hideBackgroundImage("))
    XCTAssertTrue(bg.contains("isDarkTheme: themeManager.active.isDark"))
    XCTAssertTrue(bg.contains("hideBgDark: settings.bool(\"theme.hideBgDark\")"))
    XCTAssertTrue(bg.contains("settings.bool(\"theme.dynamicBg\")"))
    XCTAssertTrue(bg.contains("AsyncImage(url: parsed)"))
  }

  func testBackgroundAndFontShadowAppliedToShell() {
    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    XCTAssertTrue(shell.contains("LxScreenBackground(player: container.player)"))
    XCTAssertTrue(shell.contains(".modifier(LxFontShadow())"))
  }
}

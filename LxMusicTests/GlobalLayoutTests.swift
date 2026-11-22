import XCTest
@testable import LxMusic

@MainActor
final class GlobalLayoutTests: XCTestCase {
  private func source(_ relative: String) -> String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent(relative)
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  func testMenuButtonSitsAfterSpacerInTopBar() {
    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    let topBar = shell.components(separatedBy: "private var topBar").last ?? ""
    let spacer = topBar.range(of: "Spacer()")
    let menu = topBar.range(of: "line.3.horizontal")
    XCTAssertNotNil(spacer)
    XCTAssertNotNil(menu)
    XCTAssertEqual(menu!.lowerBound > spacer!.lowerBound, true,
                   "菜单按钮应在 Spacer() 之后（即 topBar 右侧）")
  }
}

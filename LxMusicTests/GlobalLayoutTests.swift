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

  func testQueueButtonLivesInPlayerBarNotTopBar() {
    let playerBar = source("LxMusic/Navigation/LxPlayerBar.swift")
    XCTAssertTrue(playerBar.contains("onOpenQueue"), "播放条应接收 onOpenQueue")
    XCTAssertTrue(playerBar.contains("Image(\"QueueList\")"), "播放条应含队列图标")

    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    let topBar = shell.components(separatedBy: "private var topBar").last ?? ""
    XCTAssertFalse(topBar.contains("QueueList"), "顶栏不应再有队列按钮")
  }

  func testPlayerBarButtonsRaisedAboveHomeIndicator() {
    let playerBar = source("LxMusic/Navigation/LxPlayerBar.swift")
    XCTAssertTrue(playerBar.contains(".padding(.bottom, 14)"),
                  "按钮行需底部 padding 抬高避开 Home Indicator")
    XCTAssertTrue(playerBar.contains(".ignoresSafeArea(edges: .bottom)"),
                  "背景需延伸覆盖 Home Indicator 区域")
  }
}

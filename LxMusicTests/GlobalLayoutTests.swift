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

  func testMenuButtonSitsAfterLeadingSpacerInTopBar() {
    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    let topBar = shell.components(separatedBy: "private var topBar").last ?? ""
    let leadingPlaceholder = topBar.range(of: "Color.clear.frame(width: 32, height: 36)")
    let menu = topBar.range(of: "line.3.horizontal")
    XCTAssertNotNil(leadingPlaceholder)
    XCTAssertNotNil(menu)
    XCTAssertEqual(menu!.lowerBound > leadingPlaceholder!.lowerBound, true,
                   "菜单按钮应在左侧等宽占位之后（即 topBar 右侧）")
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

  func testTopBarTitleIsCentered() {
    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    let topBar = shell.components(separatedBy: "private var topBar").last ?? ""
    XCTAssertTrue(topBar.contains(".frame(maxWidth: .infinity)"),
                  "topBar 标题需撑满可用宽度")
    XCTAssertTrue(topBar.contains(".multilineTextAlignment(.center)"),
                  "topBar 标题需居中对齐")
  }

  func testAllCustomTitleBarsAreCentered() {
    let queue = source("LxMusic/Features/Player/PlayerQueueSheet.swift")
    XCTAssertTrue(queue.contains(".multilineTextAlignment(.center)"),
                  "播放队列标题需居中")

    let componentsTail = source("LxMusic/DesignSystem/Components.swift")
      .components(separatedBy: "struct AppBar").last ?? ""
    let appBar = componentsTail.components(separatedBy: "struct NavBackButton").first ?? ""
    XCTAssertTrue(appBar.contains("alignment: .center"),
                  "AppBar 标题需居中")

    let playingTail = source("LxMusic/Features/Player/NowPlayingView.swift")
      .components(separatedBy: "private var header").last ?? ""
    let header = playingTail.components(separatedBy: "private var pager").first ?? ""
    XCTAssertTrue(header.contains(".multilineTextAlignment(.center)"),
                  "播放页 header 标题需居中")
  }

  func testSongListDetailHasFixedHeaderAndSystemBack() {
    let detail = source("LxMusic/Features/SongList/SongListDetailView.swift")
    XCTAssertTrue(detail.contains("showsBuiltInHeader: false"),
                  "歌单详情需关闭 OnlineListView 内置头部")

    let bodyTail = detail.components(separatedBy: "var body: some View").last ?? ""
    let body = bodyTail.components(separatedBy: "// MARK: - 顶部返回导航栏").first ?? ""
    let nav = body.range(of: "detailNavBar")
    let header = body.range(of: "fixedHeader")
    let list = body.range(of: "OnlineListView")
    XCTAssertNotNil(nav)
    XCTAssertNotNil(header)
    XCTAssertNotNil(list)
    if let nav, let header, let list {
      XCTAssertEqual(nav.lowerBound < header.lowerBound, true,
                     "detailNavBar 应位于 fixedHeader 之前")
      XCTAssertEqual(header.lowerBound < list.lowerBound, true,
                     "fixedHeader 应位于 OnlineListView 之前")
    }

    XCTAssertTrue(detail.contains("Image(systemName: \"chevron.left\")"),
                  "顶部导航栏需使用系统 chevron.left 返回图标")
    XCTAssertTrue(detail.contains("dismiss()"),
                  "顶部返回按钮需调用 dismiss()")

    let actionTail = detail.components(separatedBy: "private var actionBar").last ?? ""
    let actionBar = actionTail.components(separatedBy: "private func actionButton").first ?? ""
    XCTAssertFalse(actionBar.contains("i18n.t(\"back\")"),
                   "actionBar 不应再有返回按钮")
  }

  func testDescriptionFlattensNewlinesAndLimitsToThreeLines() {
    let detail = source("LxMusic/Features/SongList/SongListDetailView.swift")
    XCTAssertTrue(detail.contains("replacingOccurrences(of: \"\\n\", with: \" \")"),
                  "歌单简介需将换行替换为空格")
    XCTAssertTrue(detail.contains(".lineLimit(3)"),
                  "歌单简介最多显示 3 行")
  }

  func testOnlineListViewHeaderCanBeHidden() {
    let list = source("LxMusic/Features/Components/OnlineListView.swift")
    XCTAssertTrue(list.contains("showsBuiltInHeader"),
                  "OnlineListView 需支持隐藏内置头部")
    XCTAssertTrue(list.contains("if showsBuiltInHeader, let header"),
                  "内置头部渲染需受 showsBuiltInHeader 控制")
  }

  func testTitleBarsAvoidZStackSpacerThatInflatesHeightOnIOS15() {
    let cases: [(String, String, String)] = [
      ("LxMusic/Navigation/DrawerTabShell.swift", "private var topBar", "private func page<Content: View>"),
      ("LxMusic/Features/Player/NowPlayingView.swift", "private var header", "// MARK: - 双页滑动"),
      ("LxMusic/Features/SongList/SongListDetailView.swift", "private var detailNavBar", "// MARK: - 固定信息头部")
    ]
    for (file, marker, endMarker) in cases {
      let tail = source(file).components(separatedBy: marker).last ?? ""
      let fragment = tail.components(separatedBy: endMarker).first ?? ""
      XCTAssertFalse(fragment.contains("ZStack"),
                     "\(file) 标题栏不应使用 ZStack：iOS 15 下 Spacer 会填充其高度提案导致导航膨胀")
      XCTAssertFalse(fragment.contains("Spacer"),
                     "\(file) 标题栏不应使用 Spacer，改用等宽占位保证居中")
    }
  }

  func testTitleBarColorPlaceholdersConstrainHeight() {
    let cases: [(String, String)] = [
      ("LxMusic/Navigation/DrawerTabShell.swift", "Color.clear.frame(width: 32)"),
      ("LxMusic/Features/Player/PlayerQueueSheet.swift", "Color.clear.frame(width: 32)"),
      ("LxMusic/Features/Player/NowPlayingView.swift", "Color.clear.frame(width: 40)"),
      ("LxMusic/Features/SongList/SongListDetailView.swift", "Color.clear.frame(width: 38)")
    ]
    for (file, unbounded) in cases {
      XCTAssertFalse(source(file).contains(unbounded),
                     "\(file) 的 Color.clear 占位缺少高度约束，iOS 15 上会撑满导航区域")
    }
  }
}

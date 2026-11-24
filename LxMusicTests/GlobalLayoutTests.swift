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

  func testPlayerBarSitsFlushAtBottom() {
    let playerBar = source("LxMusic/Navigation/LxPlayerBar.swift")
    XCTAssertTrue(playerBar.contains(".padding(.top, 6)"),
                  "播放条保留顶部间距，去掉底部 padding 使整体下移 20 紧贴屏幕底部")
    XCTAssertFalse(playerBar.contains(".padding(.bottom, 14)"),
                   "不再用底部 padding 抬高播放条")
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
    let header = playingTail.components(separatedBy: "private var middleStage").first ?? ""
    XCTAssertTrue(header.contains(".multilineTextAlignment(.center)"),
                  "播放页 header 标题需居中")
  }

  func testSongListDetailHasFixedHeaderAndShellTopBar() {
    let detail = source("LxMusic/Features/SongList/SongListDetailView.swift")
    XCTAssertTrue(detail.contains("showsBuiltInHeader: false"),
                  "歌单详情需关闭 OnlineListView 内置头部")

    let bodyTail = detail.components(separatedBy: "var body: some View").last ?? ""
    let body = bodyTail.components(separatedBy: "// MARK: - 固定信息头部").first ?? ""
    let header = body.range(of: "fixedHeader")
    let list = body.range(of: "OnlineListView")
    XCTAssertNotNil(header)
    XCTAssertNotNil(list)
    if let header, let list {
      XCTAssertEqual(header.lowerBound < list.lowerBound, true,
                     "fixedHeader 应位于 OnlineListView 之前")
    }

    XCTAssertTrue(detail.contains(".navigationBarHidden(true)"),
                  "系统导航栏需保持隐藏")
    XCTAssertTrue(detail.contains("detailChrome.title = displayName"),
                  "详情页需把标题交给 shell 顶栏")
    XCTAssertTrue(detail.contains("detailChrome.onBack = { dismiss() }"),
                  "详情页需把返回交给 shell 顶栏")
    XCTAssertFalse(detail.contains("private var detailNavBar"),
                   "详情页不应再自绘返回导航栏，避免与 shell 顶栏重复")

    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    XCTAssertTrue(shell.contains("if let onBack = detailChrome.onBack"),
                  "shell 顶栏需在详情页显示返回按钮")
    XCTAssertTrue(shell.contains("Text(detailChrome.title ?? i18n.t(selectedTab.titleKey))"),
                  "shell 顶栏需在详情页显示详情标题")
    XCTAssertTrue(shell.contains("Image(systemName: \"chevron.left\")"),
                  "shell 顶栏返回按钮使用 chevron.left")
    XCTAssertTrue(shell.contains("Image(systemName: \"line.3.horizontal\")"),
                  "shell 顶栏保留右侧汉堡按钮")

    XCTAssertTrue(detail.contains("private var collectButton"),
                  "收藏按钮应并入封面右侧头部")
    XCTAssertTrue(detail.contains("private var playAllButton"),
                  "播放全部按钮应并入封面右侧头部")
  }

  func testFixedHeaderRightColumnHasBoundedHeight() {
    let detail = source("LxMusic/Features/SongList/SongListDetailView.swift")
    XCTAssertFalse(detail.contains("minHeight: 70"),
                   "封面右侧列不能用 minHeight，否则会吸收额外高度导致头部膨胀")
    XCTAssertTrue(detail.contains("ZStack(alignment: .bottomLeading)"),
                  "封面右侧按钮需用底部对齐 ZStack 贴住封面底部")
    XCTAssertTrue(detail.contains(".frame(height: 70)"),
                  "封面右侧列需固定 70pt")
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
      ("LxMusic/Features/Player/NowPlayingView.swift", "private var header", "// MARK: - 中间展示区")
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
      ("LxMusic/Navigation/PlayerQueueSheet.swift", "Color.clear.frame(width: 32)"),
      ("LxMusic/Features/Player/NowPlayingView.swift", "Color.clear.frame(width: 40)"),
      ("LxMusic/Features/SongList/SongListDetailView.swift", "Color.clear.frame(width: 38)")
    ]
    for (file, unbounded) in cases {
      XCTAssertFalse(source(file).contains(unbounded),
                     "\(file) 的 Color.clear 占位缺少高度约束，iOS 15 上会撑满导航区域")
    }
  }

  func testCommentEntryUsesInjectedOnlineService() {
    let nowPlaying = source("LxMusic/Features/Player/NowPlayingView.swift")
    XCTAssertTrue(nowPlaying.contains("let onlineService: OnlineSourceService"),
                  "播放页需直接注入在线音源服务")
    XCTAssertTrue(nowPlaying.contains("moreButton(icon: \"bubble.right\") {"),
                  "评论按钮不应因环境服务缺失而置灰")
    let root = source("LxMusic/App/RootView.swift")
    XCTAssertTrue(root.contains("onlineService: container.onlineService"),
                  "根视图需把在线服务传给播放页")
  }
}

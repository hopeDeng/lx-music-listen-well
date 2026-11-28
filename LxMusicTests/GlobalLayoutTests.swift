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

  private func cancellationActionSnippets(_ relative: String) -> [String] {
    source(relative)
      .components(separatedBy: "ToolbarItem(placement: .cancellationAction)")
      .dropFirst()
      .map { String($0.prefix(600)) }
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
    XCTAssertFalse(playerBar.contains(".padding(.top, 6)"),
                   "播放条不应再有顶部 padding")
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
    XCTAssertFalse(detail.contains("ZStack(alignment: .bottomLeading)"),
                   "描述与按钮需垂直布局，避免重叠")
    XCTAssertTrue(detail.contains("VStack(alignment: .leading, spacing: 4)"),
                  "描述与按钮行需用 4pt 垂直间距，给描述留足两行空间")
    XCTAssertTrue(detail.contains("Spacer(minLength: 0)"),
                  "Spacer 不能再占用固定 8pt，否则描述只能显示一行")

    XCTAssertTrue(detail.contains(".frame(height: 76)"),
                  "封面右侧列需固定 76pt，按钮行底部对齐封面底部")
    XCTAssertTrue(detail.contains(".padding(.vertical, 8)"),
                  "歌单详情头部纵向边距需为 8，保持总高 92")

  }

  func testSongListDetailUsesCompactCoverAndButtons() {
    let detail = source("LxMusic/Features/SongList/SongListDetailView.swift")
    let headerTail = detail.components(separatedBy: "private var fixedHeader").last ?? ""
    let header = headerTail.components(separatedBy: "// MARK: - 胶囊按钮").first ?? ""

    XCTAssertTrue(detail.contains("i18n.t(\"list_desc_fallback\")"),
                   "没有简介时需显示友好提示")
    XCTAssertTrue(detail.contains(".font(.system(size: 12, weight: .semibold))"),
                   "按钮字号需调大到 12")
    XCTAssertTrue(detail.contains(".frame(width: 76, height: 76)"),
                  "歌单详情封面需为 76×76")
    XCTAssertEqual(detail.components(separatedBy: ".frame(height: 32)").count - 1, 2,
                  "收藏和播放全部按钮高度需为 32")


    let desc = header.range(of: "Text(displayDescFlat)")
    let spacer = header.range(of: "Spacer(minLength: 0)")
    let buttons = header.range(of: "HStack(spacing: 8)")
    XCTAssertNotNil(desc)
    XCTAssertNotNil(spacer)
    XCTAssertNotNil(buttons)
    if let desc, let spacer, let buttons {
      XCTAssertLessThan(desc.lowerBound, spacer.lowerBound)
      XCTAssertLessThan(spacer.lowerBound, buttons.lowerBound)
      let buttonSpacer = header.range(
        of: "Spacer(minLength: 8)",
        range: buttons.lowerBound..<header.endIndex
      )
      XCTAssertNotNil(buttonSpacer, "按钮行需用 Spacer 实现水平 space-between")
    }
  }


  func testDescriptionFlattensNewlinesAndLimitsToTwoLines() {
    let detail = source("LxMusic/Features/SongList/SongListDetailView.swift")
    XCTAssertTrue(detail.contains("replacingOccurrences(of: \"\\n\", with: \" \")"),
                  "歌单简介需将换行替换为空格")
    XCTAssertTrue(detail.contains(".lineLimit(2)"),
                  "歌单简介最多显示 2 行")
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

  func testAboutUsesSoundIsleAssetsAndFollowDeveloperCopy() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    let about = source("LxMusic/Features/Settings/AboutView.swift")

    XCTAssertTrue(about.contains("Image(\"soundisle-logo\")"),
                  "关于页顶部需使用 SoundIsle 图标资源")
    XCTAssertTrue(about.contains("Image(\"douyin-code\")"),
                  "关于页需展示抖音二维码资源")
    XCTAssertTrue(about.contains("关注开发者"))
    XCTAssertFalse(about.contains("支持开发者"))
    XCTAssertFalse(about.contains("打赏二维码占位"))

    let assets = root.appendingPathComponent("LxMusic/Assets.xcassets")
    XCTAssertTrue(FileManager.default.fileExists(
      atPath: assets.appendingPathComponent("soundisle-logo.imageset/Contents.json").path
    ))
    XCTAssertTrue(FileManager.default.fileExists(
      atPath: assets.appendingPathComponent("douyin-code.imageset/Contents.json").path
    ))
    XCTAssertTrue(FileManager.default.fileExists(
      atPath: assets.appendingPathComponent("soundisle-logo.imageset/soundisle-logo.png").path
    ))
    XCTAssertTrue(FileManager.default.fileExists(
      atPath: assets.appendingPathComponent("douyin-code.imageset/douyin-code.jpg").path
    ))
  }

  func testPlatformSelectorLivesInShellTopBar() {
    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    XCTAssertTrue(shell.contains("private var platformSelector"),
                   "平台选择需统一由 shell 顶栏渲染")
    XCTAssertTrue(shell.contains("case .search"),
                   "不同页签需映射不同平台列表")
    XCTAssertTrue(shell.contains("search.availableSources"),
                   "搜索页平台列表需来自 shell 持有的 SearchViewModel")
    XCTAssertTrue(shell.contains("SongListCategoryViewModel.sourceIds"),
                   "歌单页平台列表需来自 shell 持有的 SongListCategoryViewModel")
    XCTAssertTrue(shell.contains("LeaderboardViewModel.sources"),
                   "排行榜平台列表需来自 shell 持有的 LeaderboardViewModel")
    XCTAssertTrue(shell.contains("await search.selectSource(id)"))
    XCTAssertTrue(shell.contains("await songList.selectSource(id)"))
    XCTAssertTrue(shell.contains("await leaderboard.selectSource(id)"))
    XCTAssertTrue(shell.contains(".frame(width: 84"),
                   "顶栏左右槽位需等宽以保证标题居中")
    XCTAssertFalse(shell.contains("SearchViewModel.Mode.allCases"),
                   "歌曲/歌单切换应下移到搜索页内容顶部")

    for file in [
      "LxMusic/Features/Search/SearchView.swift",
      "LxMusic/Features/SongList/SongListCategoryView.swift",
      "LxMusic/Features/Leaderboard/LeaderboardView.swift"
    ] {
      XCTAssertFalse(source(file).contains("private var sourceSelector"),
                     "\(file) 不应再自带平台选择")
    }
  }

  func testPlatformSelectorUsesCapsuleDropdown() {
    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    let selector = shell
      .components(separatedBy: "private var platformSelector").last ?? ""
      .components(separatedBy: "private var topBar").first ?? ""
    XCTAssertTrue(selector.contains("Menu {"), "平台选择需使用 Menu")
    XCTAssertTrue(selector.contains("Label(platformName(id), systemImage: \"checkmark\")"),
                  "当前平台需在菜单中勾选")
    XCTAssertTrue(selector.contains("Image(systemName: \"chevron.down\")"),
                  "平台选择右侧需显示下拉箭头")
    XCTAssertTrue(selector.contains(".minimumScaleFactor(0.7)"),
                  "平台名过长时需自动缩小避免截断")
    XCTAssertTrue(selector.contains(".frame(width: 84, height: 32)"),
                  "平台胶囊需保持顶栏左侧 84pt 宽")
    XCTAssertTrue(selector.contains(".clipShape(Capsule())"),
                  "平台选择需使用胶囊样式")
    XCTAssertTrue(selector.contains("Capsule().stroke("),
                  "平台胶囊需有边框")
  }

  func testSearchModeSelectorLivesInSearchView() {
    let search = source("LxMusic/Features/Search/SearchView.swift")
    XCTAssertTrue(search.contains("private var typeSelector"),
                  "歌曲/歌单切换需下移到 SearchView 内容顶部")
    XCTAssertTrue(search.contains("SearchViewModel.Mode.allCases"))
    XCTAssertTrue(search.contains("await viewModel.selectMode(mode)"))

    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    XCTAssertFalse(shell.contains("SearchViewModel.Mode.allCases"),
                   "shell 顶栏不再渲染歌曲/歌单切换")
  }

  func testSearchModeSelectorUsesCapsuleDropdown() {
    let search = source("LxMusic/Features/Search/SearchView.swift")
    let selector = search
      .components(separatedBy: "private var typeSelector").last ?? ""
      .components(separatedBy: "private var searchInput").first ?? ""
    XCTAssertTrue(selector.contains("Menu {"), "歌曲/歌单切换需使用 Menu")
    XCTAssertTrue(selector.contains("Label(modeTitle(mode), systemImage: \"checkmark\")"),
                  "当前搜索模式需在菜单中勾选")
    XCTAssertTrue(selector.contains("Image(systemName: \"chevron.down\")"),
                  "歌曲/歌单切换右侧需显示下拉箭头")
    XCTAssertTrue(selector.contains(".frame(width: 84, height: 28)"),
                  "搜索模式胶囊需保持 84pt 宽")
    XCTAssertTrue(selector.contains(".clipShape(Capsule())"),
                  "搜索模式切换需使用胶囊样式")
  }


  func testOnlineSongRowUsesNonExclusiveGestures() {
    let row = source("LxMusic/Features/Components/OnlineSongRow.swift")

    XCTAssertFalse(row.contains("exclusively(before:"),
                   "行手势不应使用排他组合，避免抢占 ScrollView/TabView 滚动")
    XCTAssertTrue(row.contains("onLongPressGesture"),
                  "长按多选需改用 onLongPressGesture")
    XCTAssertTrue(row.contains("onTapGesture"),
                  "点击播放需改用 onTapGesture")
    XCTAssertTrue(row.contains("longPressTriggered"),
                  "需有标记抑制长按后的误触点击")
  }

  func testOnlineListViewUsesLibrarySongRow() {
    let list = source("LxMusic/Features/Components/OnlineListView.swift")

    XCTAssertTrue(list.contains("LibrarySongRow("),
                  "OnlineListView 应实例化 LibrarySongRow")
    XCTAssertFalse(list.contains("OnlineSongRow("),
                   "OnlineListView 不应再实例化 OnlineSongRow")
    XCTAssertTrue(list.contains("MusicInfo(onlineSong: song)"),
                  "OnlineListView 应把 OnlineSong 转为 MusicInfo 传给 LibrarySongRow")
    XCTAssertFalse(list.contains("style: .online"),
                   "OnlineListView 不应再使用在线双轨样式")
    XCTAssertFalse(list.contains("MultiSelectModel"),
                   "OnlineListView 不应再保留多选模型")
    XCTAssertFalse(list.contains("MultipleModeBar"),
                   "OnlineListView 不应再显示多选底栏")
    XCTAssertFalse(list.contains("SongMenuSheet"),
                   "OnlineListView 不应再弹出外抛菜单")
    XCTAssertFalse(list.contains("isMultiSelect"),
                   "OnlineListView 不应再暴露多选参数")
    XCTAssertTrue(list.contains("library.isLoved(info)"),
                  "OnlineListView 应读取收藏状态")
    XCTAssertTrue(list.contains("library.toggleLove(info)"),
                  "OnlineListView 应接线收藏切换")
    XCTAssertTrue(list.contains("library.remove(info, from: listID)"),
                  "OnlineListView 应接线移除")
    XCTAssertTrue(list.contains("playback.playNext(info)"),
                  "OnlineListView 应接线下一首播放")
  }

  func testLibrarySongRowUsesVerticalDots() {
    let row = source("LxMusic/Features/Library/LibrarySongRow.swift")

    XCTAssertTrue(row.contains("Text(\"⋮\")"),
                  "右侧三点应为竖向文字字形")
    XCTAssertTrue(row.contains(".font(.system(size: 16))"),
                  "竖向三点字号需保持与在线行一致")
    XCTAssertTrue(row.contains("c-350"),
                  "竖向三点颜色需保持与在线行一致")
    XCTAssertTrue(row.contains(".padding(.horizontal, 16)"),
                  "竖向三点左右 padding 需保持与在线行一致")
    XCTAssertFalse(row.contains("Image(systemName: \"ellipsis\")"),
                   "不应再使用横向 ellipsis")
  }

  func testLibrarySongRowHasHorizontalInset() {
    let row = source("LxMusic/Features/Library/LibrarySongRow.swift")

    XCTAssertTrue(row.contains(".padding(.horizontal, 10)"),
                  "歌曲行左侧需与封面一样距离屏幕 10pt")
    XCTAssertTrue(row.contains(".padding(.horizontal, 10)\n    .padding(.vertical, 7)"),
                  "歌曲行横向边距需在纵向边距之前统一应用")
  }

  func testLibrarySongRowUsesSingleLibraryStyle() {
    let row = source("LxMusic/Features/Library/LibrarySongRow.swift")

    XCTAssertFalse(row.contains("enum LibrarySongRowStyle"),
                   "LibrarySongRow 不应保留样式枚举")
    XCTAssertFalse(row.contains("onlineRow"),
                   "LibrarySongRow 不应保留在线分支")
    XCTAssertFalse(row.contains("onLongPressGesture"),
                   "库内原生行不应保留长按多选手势")
    XCTAssertFalse(row.contains("exclusively(before:"),
                   "库内原生行不应保留排他手势")
    XCTAssertTrue(row.contains("CoverImage"),
                  "库内原生行应显示封面")
    XCTAssertTrue(row.contains("SourceBadge"),
                  "库内原生行应显示来源徽章")
    XCTAssertTrue(row.contains("if showSource"),
                  "来源徽章应按 showSource 控制")
    XCTAssertTrue(row.contains("displayIndex"),
                  "行序号应从 1 开始")
    XCTAssertTrue(row.contains("Menu"),
                  "库内原生行应使用行内菜单")
  }

  func testLibrarySongRowHasOnlineMenuItems() {
    let row = source("LxMusic/Features/Library/LibrarySongRow.swift")

    XCTAssertTrue(row.contains("i18n.t(\"add_to\")"),
                  "行内菜单需提供添加到...")
    XCTAssertTrue(row.contains("AddToPlaylistSheet(songs:"),
                  "添加到...需复用 AddToPlaylistSheet")
    XCTAssertTrue(row.contains("detailPageURL()"),
                  "歌曲详情页与分享需复用详情链接")
    XCTAssertTrue(row.contains("i18n.t(\"music_source_detail\")"),
                  "行内菜单需提供歌曲详情页")
    XCTAssertTrue(row.contains("i18n.t(\"list_remove_cache\")"),
                  "行内菜单需提供置灰的清理缓存项")
    XCTAssertTrue(row.contains("i18n.t(\"dislike\")"),
                  "行内菜单需提供不喜欢")
    XCTAssertTrue(row.contains("isDisliked"),
                  "不喜欢需读取已屏蔽状态")
    XCTAssertTrue(row.contains("onDislike"),
                  "不喜欢需外抛确认后的动作")
  }

  func testLibrarySongRowShareMatchesOnlineMenu() {
    let row = source("LxMusic/Features/Library/LibrarySongRow.swift")

    XCTAssertTrue(row.contains("settings.string(\"common.shareType\")"),
                  "分享需读取在线菜单的分享方式设置")
    XCTAssertTrue(row.contains("settings.string(\"download.fileName\")"),
                  "分享文案需使用在线菜单的命名模板")
    XCTAssertTrue(row.contains("UIPasteboard.general.string = shareText"),
                  "剪贴板分享需复制在线菜单格式的文案")
  }

  func testOnlineListViewWiresDislikeForLibrarySongRow() {
    let list = source("LxMusic/Features/Components/OnlineListView.swift")

    XCTAssertTrue(list.contains("@EnvironmentObject private var dislike: DislikeStore"),
                  "OnlineListView 需读取不喜欢状态")
    XCTAssertTrue(list.contains("dislike.hasDislike(info)"),
                  "OnlineListView 需传入已不喜欢状态")
    XCTAssertTrue(list.contains("dislike.add(name: info.name, singer: info.singer)"),
                  "OnlineListView 需接线添加不喜欢")
    XCTAssertTrue(list.contains("playback.playNext(manual: true)"),
                  "不喜欢当前歌曲时需切歌")
  }

  func testOnlineSongHasSharedDetailPageURL() {
    let models = source("LxMusic/Core/OnlineSources/OnlineModels.swift")
    let menu = source("LxMusic/Features/Components/SongMenuSheet.swift")

    XCTAssertTrue(models.contains("func detailPageURL()"),
                  "详情链接需下沉到 OnlineSong 供菜单复用")
    XCTAssertTrue(menu.contains("song.detailPageURL()"),
                  "在线菜单需改用共享详情链接")
    XCTAssertFalse(menu.contains("static func detailPageURL(for"),
                  "在线菜单不应保留重复详情链接实现")
    XCTAssertFalse(menu.contains("Self.detailPageURL(for:"),
                  "在线菜单不应再调用静态详情链接")
  }

  func testLibrarySongRowResolvesMissingCoverLazily() {
    let components = source("LxMusic/DesignSystem/Components.swift")
    let row = source("LxMusic/Features/Library/LibrarySongRow.swift")

    XCTAssertTrue(components.contains("resolveURL: (() async -> String?)?"),
                  "CoverImage 应支持异步封面 URL 解析")
    XCTAssertTrue(components.contains(".task(id: seed)"),
                  "CoverImage 应在行复用时按 seed 重新解析")
    XCTAssertTrue(components.contains("resolvedURL = nil"),
                  "行复用时应清空上一条解析结果")
    XCTAssertTrue(components.contains("resolvedSeed == seed"),
                  "解析结果应与当前 seed 绑定")
    XCTAssertTrue(row.contains("@Environment(\\.onlineCoverResolver)"),
                  "LibrarySongRow 应读取环境封面解析器")
    XCTAssertTrue(row.contains("song.picUrl?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true"),
                  "LibrarySongRow 只在无有效封面时解析")
    XCTAssertTrue(row.contains("resolveURL: coverResolveURL"),
                  "LibrarySongRow 应把解析闭包传给 CoverImage")
  }

  func testLeaderboardUsesCardGridAndSearchableDetail() {
    let view = source("LxMusic/Features/Leaderboard/LeaderboardView.swift")
    XCTAssertTrue(view.contains("LeaderboardCardGrid("))
    XCTAssertFalse(view.contains("BoardsDrawer("))
    XCTAssertFalse(view.contains("sourceSelector"))

    let grid = source("LxMusic/Features/Leaderboard/LeaderboardCardGrid.swift")
    XCTAssertTrue(grid.contains("viewModel.boards"))
    XCTAssertTrue(grid.contains("NavigationLink("))
    XCTAssertTrue(grid.contains("BoardDetailView("))

    let detail = source("LxMusic/Features/Leaderboard/BoardDetailView.swift")
    XCTAssertTrue(detail.contains("TextField(i18n.t(\"nav_search\")"))
    XCTAssertTrue(detail.contains("BoardDetailViewModel("))
    XCTAssertTrue(detail.contains("OnlineListView("))
    XCTAssertTrue(detail.contains("detailChrome.onBack = { dismiss() }"))
  }

  func testBoardDetailPutsSearchBelowCompactCoverHeader() {
    let detail = source("LxMusic/Features/Leaderboard/BoardDetailView.swift")
    let body = detail
      .components(separatedBy: "var body: some View").last ?? ""
      .components(separatedBy: "private var searchBar").first ?? ""
    let header = body.range(of: "fixedHeader")
    let search = body.range(of: "searchBar")
    let list = body.range(of: "OnlineListView")
    XCTAssertNotNil(header)
    XCTAssertNotNil(search)
    XCTAssertNotNil(list)
    if let header, let search, let list {
      XCTAssertLessThan(header.lowerBound, search.lowerBound,
                        "榜单详情搜索框需在封面头部下方")
      XCTAssertLessThan(search.lowerBound, list.lowerBound,
                        "榜单详情搜索框需在歌曲列表之前")
    }

    let headerTail = detail.components(separatedBy: "private var fixedHeader").last ?? ""
    XCTAssertTrue(headerTail.contains(".frame(width: 76, height: 76)"),
                  "榜单详情封面需缩小到 76×76")
    XCTAssertTrue(headerTail.contains(".frame(height: 76)"),
                  "榜单详情右列需与封面同高，按钮行底部对齐封面底部")
    XCTAssertTrue(headerTail.contains(".padding(.vertical, 8)"),
                  "榜单详情头部纵向边距需为 8，保持总高 92")
    XCTAssertTrue(headerTail.contains(".lineLimit(2)"),
                  "榜单详情描述最多两行")
    XCTAssertTrue(headerTail.contains("VStack(alignment: .leading, spacing: 4)"),
                  "榜单详情需给描述留足两行空间")
    XCTAssertTrue(headerTail.contains("Spacer(minLength: 0)"),
                  "榜单详情 Spacer 不能再压缩两行描述")
  }

  func testMyListsUseCardGridWithoutAuditionAndTempLists() {
    let mine = source("LxMusic/Features/Library/MineView.swift")
    XCTAssertTrue(mine.contains("MyListCardGrid("))
    XCTAssertFalse(mine.contains("MyListDrawer("))
    XCTAssertFalse(mine.contains("activeListID"))
    XCTAssertFalse(mine.contains("UserLibraryStore.tempID"))

    let grid = source("LxMusic/Features/Library/MyListCardGrid.swift")
    XCTAssertTrue(grid.contains("library.loveList"))
    XCTAssertTrue(grid.contains("library.userPlaylists"))
    XCTAssertTrue(grid.contains("library.recent"))
    XCTAssertTrue(grid.contains("firstSongCover"))
    XCTAssertTrue(grid.contains("i18n.t(\"list_recent_desc\")"))
    XCTAssertFalse(grid.contains("UserLibraryStore.defaultID"))
    XCTAssertFalse(grid.contains("UserLibraryStore.tempID"))

    let drawer = source("LxMusic/Features/Library/MyListDrawer.swift")
    XCTAssertFalse(drawer.contains("UserLibraryStore.defaultID"))
    XCTAssertFalse(drawer.contains("UserLibraryStore.tempID"))

    let manage = source("LxMusic/Features/Library/ListManageMenu.swift")
    XCTAssertFalse(manage.contains("UserLibraryStore.defaultID"))
    XCTAssertFalse(manage.contains("UserLibraryStore.tempID"))

    let zh = source("LxMusic/Resources/lang/zh-cn.json")
    XCTAssertTrue(zh.contains("\"list_recent_desc\": \"最近听过的100首\""))
  }

  func testMyListDetailHasSearchAndPlayAll() {
    let detail = source("LxMusic/Features/Library/MyListDetailView.swift")
    XCTAssertTrue(detail.contains("TextField(i18n.t(\"nav_search\")"))
    XCTAssertTrue(detail.contains("ListMusicSearchOverlay.filter"))
    XCTAssertTrue(detail.contains("OnlineListView("))
    XCTAssertTrue(detail.contains("playback.play(queue:"))
    XCTAssertTrue(detail.contains("detailChrome.onBack = { dismiss() }"))
    XCTAssertTrue(detail.contains("listID: id == Self.recentID ? nil : id"),
                  "最近播放不应暴露无效的移除歌曲操作")
  }

  func testMyListDetailPutsSearchBelowCompactCoverHeader() {
    let detail = source("LxMusic/Features/Library/MyListDetailView.swift")
    let body = detail
      .components(separatedBy: "var body: some View").last ?? ""
      .components(separatedBy: "private var searchBar").first ?? ""
    let header = body.range(of: "fixedHeader")
    let search = body.range(of: "searchBar")
    let list = body.range(of: "OnlineListView")
    XCTAssertNotNil(header)
    XCTAssertNotNil(search)
    XCTAssertNotNil(list)
    if let header, let search, let list {
      XCTAssertLessThan(header.lowerBound, search.lowerBound,
                        "我的列表详情搜索框需在封面头部下方")
      XCTAssertLessThan(search.lowerBound, list.lowerBound,
                        "我的列表详情搜索框需在歌曲列表之前")
    }

    let headerTail = detail.components(separatedBy: "private var fixedHeader").last ?? ""
    XCTAssertTrue(headerTail.contains(".frame(width: 76, height: 76)"),
                  "我的列表详情封面需缩小到 76×76")
    XCTAssertTrue(headerTail.contains(".frame(height: 76)"),
                  "我的列表详情右列需与封面同高，按钮行底部对齐封面底部")
    XCTAssertTrue(headerTail.contains(".padding(.vertical, 8)"),
                  "我的列表详情头部纵向边距需为 8，保持总高 92")
    XCTAssertTrue(headerTail.contains(".lineLimit(2)"),
                  "我的列表详情描述最多两行")
    XCTAssertTrue(headerTail.contains("VStack(alignment: .leading, spacing: 4)"),
                  "我的列表详情需给描述留足两行空间")
    XCTAssertTrue(headerTail.contains("Spacer(minLength: 0)"),
                  "我的列表详情 Spacer 不能再压缩两行描述")
  }

  func testOnlineListCallSitesUseNativeLibraryRow() {
    let files = [
      "LxMusic/Features/Leaderboard/LeaderboardView.swift",
      "LxMusic/Features/SongList/SongListDetailView.swift",
      "LxMusic/Features/Library/MineView.swift",
      "LxMusic/Features/Search/SearchView.swift"
    ]

    for relative in files {
      let text = source(relative)
      XCTAssertFalse(text.contains("isMultiSelect: $isMultiSelect"),
                      "\(relative) 不应再传 isMultiSelect")
      XCTAssertFalse(text.contains("@State private var isMultiSelect"),
                      "\(relative) 不应再保留多选状态")
    }
  }

  func testDoneKeyExistsInAllLanguages() {
    XCTAssertTrue(source("LxMusic/Resources/lang/zh-cn.json").contains("\"done\": \"完成\""),
                  "简体中文需提供 done 文案")
    XCTAssertTrue(source("LxMusic/Resources/lang/en-us.json").contains("\"done\": \"Done\""),
                  "英文需提供 done 文案")
    XCTAssertTrue(source("LxMusic/Resources/lang/zh-tw.json").contains("\"done\": \"完成\""),
                  "繁体中文需提供 done 文案")
  }

  func testSheetCancellationActionsUseDoneLabel() {
    let files = [
      "LxMusic/Features/Components/SongMenuSheet.swift",
      "LxMusic/Features/Library/PlaylistNameSheet.swift",
      "LxMusic/Features/Library/ListManageMenu.swift",
      "LxMusic/Features/SongList/OpenSongListSheet.swift",
      "LxMusic/Features/Library/MusicPositionSheet.swift",
      "LxMusic/Features/Library/MusicToggleSourceSheet.swift"
    ]

    for relative in files {
      let actions = cancellationActionSnippets(relative)
      XCTAssertFalse(actions.isEmpty, "\(relative) 需有左上按钮")
      XCTAssertTrue(actions.allSatisfy { $0.contains("i18n.t(\"done\")") },
                    "\(relative) 左上按钮需使用 done 文案")
      XCTAssertFalse(actions.contains {
        $0.contains("i18n.t(\"cancel\")") || $0.contains("Button(\"取消\")")
      }, "\(relative) 左上按钮不应再显示取消")
    }
  }

  func testAddToPlaylistSheetUsesMultiSelectAndCreatePlaylist() {
    let sheet = source("LxMusic/Features/Components/SongMenuSheet.swift")
    XCTAssertTrue(sheet.contains("MultiSelectModel"),
                  "添加到列表页需使用 MultiSelectModel 管理目标选择")
    XCTAssertTrue(sheet.contains("MultipleModeBar"),
                  "添加到列表页需显示多选底栏")
    XCTAssertTrue(sheet.contains("PlaylistNameSheet"),
                  "添加到列表页需复用命名弹窗创建歌单")
    XCTAssertTrue(sheet.contains("createPlaylist(name:"),
                  "创建后需写入用户歌单")
    XCTAssertTrue(sheet.contains("selectedTargetIDs"),
                  "完成后需按已选目标批量提交")
    XCTAssertTrue(sheet.contains("@State private var selectedTargetIDs: Set<String>"),
                  "已选目标需按歌单 id 保存，避免下标漂移")
    XCTAssertFalse(sheet.contains(".onChange(of: multiSelect.selected)"),
                   "已选目标不应同时保存在下标与 id 两套状态")
    XCTAssertTrue(sheet.contains("guard !selectedTargetIDs.isEmpty"),
                  "空选择时不应提交")
    XCTAssertTrue(sheet.contains("firstIndex(where: { $0.id == playlist.id })"),
                  "新建歌单后需按 id 定位并自动选中")
    XCTAssertTrue(sheet.contains("AddToPlaylistCommit.execute("),
                  "提交需走可测试路径")
    XCTAssertTrue(sheet.contains("validTargetIDs: targets.map(\\.id)"),
                  "提交前需按当前目标过滤")
    XCTAssertTrue(sheet.contains("library.add(songs, to: ids, locationType: locationType)"),
                  "添加模式需批量提交到已选歌单")
    XCTAssertTrue(sheet.contains("library.move(songs, from: sourceID, to: ids, locationType: locationType)"),
                  "移动模式需批量提交到已选歌单")
    XCTAssertTrue(sheet.contains("locationType: settings.string(\"list.addMusicLocationType\")"),
                  "临时队列移动需遵循添加位置设置")
  }
}

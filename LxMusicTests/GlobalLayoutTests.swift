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
    XCTAssertTrue(playerBar.contains("Image(systemName: \"list.bullet\")"), "播放条应含系统风格队列图标")

    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    let topBar = shell.components(separatedBy: "private var topBar").last ?? ""
    XCTAssertFalse(topBar.contains("QueueList"), "顶栏不应再有队列按钮")
  }

  func testPlayerBarShowsCurrentSourceCapsuleBeforeTime() {
    let playerBar = source("LxMusic/Navigation/LxPlayerBar.swift")
    XCTAssertTrue(playerBar.contains("playback.currentPlayedSourceName"),
                  "播放条应显示自动换源成功源名称")
    let sourceTail = playerBar
      .components(separatedBy: "playback.currentPlayedSourceName").last ?? ""
    XCTAssertTrue(sourceTail.contains("Capsule()"), "源标签应为胶囊样式")
    XCTAssertTrue(sourceTail.contains("lineLimit(1)"), "源标签过长需截断")
    XCTAssertTrue(sourceTail.contains("truncationMode(.tail)"), "源标签应尾部截断")
    XCTAssertTrue(sourceTail.contains(".frame(maxWidth:"), "源标签宽度需受限，避免挤压时间文本")
    let timeline = playerBar
      .components(separatedBy: "HStack(spacing: 4) {").dropFirst().first ?? ""
    XCTAssertTrue(timeline.contains("playback.currentPlayedSourceName"),
                  "源标签应与播放时间同处时间行")
    XCTAssertTrue(timeline.contains("formatTime(player.state.currentTime)"),
                  "播放时间应与源标签同处时间行")
    let sourceRange = timeline.range(of: "playback.currentPlayedSourceName")
    let timeRange = timeline.range(of: "formatTime(player.state.currentTime)")
    if let sourceRange, let timeRange {
      XCTAssertTrue(sourceRange.lowerBound < timeRange.lowerBound,
                    "源标签应紧贴在播放时间之前")
    }
  }

  func testPlayerEngineReportsMediaFailuresToController() {
    let engine = source("LxMusic/Core/Player/PlayerEngine.swift")
    XCTAssertTrue(engine.contains("onFailure?()"),
                  "播放失败需回调控制器以换源或自动切歌")
    XCTAssertTrue(engine.contains(".AVPlayerItemFailedToPlayToEndTime"),
                  "需监听 AVPlayerItem 播放失败通知")
    XCTAssertTrue(engine.contains("observe(\\.status"),
                  "需监听 AVPlayerItem.status 失败状态")
    let attach = engine
      .components(separatedBy: "private func attachEffectFile").dropFirst().first ?? ""
    XCTAssertTrue(attach.contains("reportFailure(error.localizedDescription)"),
                  "音效起播失败需走统一失败回调")
    let resume = (engine
      .components(separatedBy: "func resume() {").dropFirst().first ?? "")
      .components(separatedBy: "\n  }").first ?? ""
    XCTAssertTrue(resume.contains("onFailure?()"),
                  "音效恢复失败需上报，避免显示播放中但无声")
  }

  func testRootViewShowsPlaybackToastOverlay() {
    let root = source("LxMusic/App/RootView.swift")
    XCTAssertTrue(root.contains("playback.toast"), "RootView 应显示播放失败 toast")
    XCTAssertTrue(root.contains("i18n.t(toast)"), "播放失败 toast 应本地化")
    XCTAssertTrue(root.contains("playback.toast = nil"), "播放失败 toast 应自动清除")
    XCTAssertTrue(root.contains("playback.toastID"), "播放失败 toast 需用 ID 避免旧计时器误清")
    XCTAssertTrue(root.contains("2_500_000_000"), "播放失败 toast 保留 2.5 秒")
  }

  func testNowPlayingViewShowsPlaybackToastOverlay() {
    let nowPlaying = source("LxMusic/Features/Player/NowPlayingView.swift")
    XCTAssertTrue(nowPlaying.contains("playback.toast"), "播放页应显示播放失败 toast")
    XCTAssertTrue(nowPlaying.contains("i18n.t(toast)"), "播放页 toast 应本地化")
    XCTAssertTrue(nowPlaying.contains("playback.toast = nil"), "播放页 toast 应自动清除")
    XCTAssertTrue(nowPlaying.contains("playback.toastID"), "播放页 toast 需用 ID 避免旧计时器误清")
  }

  func testSourceManagerViewUsesEditModeReorder() {
    let view = source("LxMusic/Features/Settings/SourceManagerView.swift")
    XCTAssertTrue(view.contains("EditButton()"), "需提供编辑模式入口")
    XCTAssertTrue(view.contains("if store.userScriptCount > 0"), "没有用户脚本时不显示编辑入口")
    XCTAssertTrue(view.contains("if isEditing && !isBundled"), "删除与更新按钮仅在编辑模式显示")
    XCTAssertTrue(view.contains("chevron.up"), "编辑模式需提供上移按钮")
    XCTAssertTrue(view.contains("chevron.down"), "编辑模式需提供下移按钮")
    XCTAssertTrue(view.contains("SourceReorder.canMove(from: IndexSet(integer: source), to: destination, in: store.scripts)"),
                  "移动前需校验内置源与无变化移动")
    XCTAssertTrue(view.contains("store.move(fromOffsets: IndexSet(integer: source), toOffset: destination)"),
                  "校验通过后需复用已有排序持久化 API")
    XCTAssertTrue(view.contains("user_api_check_update"), "编辑模式需提供检查更新按钮")
    XCTAssertTrue(view.contains("reload()"), "排序后需重新加载脚本源")
    XCTAssertFalse(view.contains(".onMove"), "不再依赖系统移动事务")
    XCTAssertFalse(view.contains("Toggle("), "不再显示允许更新弹窗开关")
    XCTAssertFalse(view.contains("allowShowUpdateAlert"), "UI 不再使用 allowShowUpdateAlert")
    XCTAssertFalse(view.contains(".onDrag"), "不能再使用自定义拖动")
    XCTAssertFalse(view.contains(".onDrop"), "不能再使用自定义投放")
  }

  func testNowPlayingViewHasQueueAndShareEntries() {
    let view = source("LxMusic/Features/Player/NowPlayingView.swift")
    let moreButtons = (view
      .components(separatedBy: "private var moreButtons").dropFirst().first ?? "")
      .components(separatedBy: "private func moreButton").first ?? ""
    let header = (view
      .components(separatedBy: "private var header").dropFirst().first ?? "")
      .components(separatedBy: "// MARK: - 中间展示区").first ?? ""

    XCTAssertTrue(moreButtons.contains("showQueue = true"), "首个 MoreBtn 需打开播放队列")
    XCTAssertTrue(moreButtons.contains("moreButton(icon: \"list.bullet\")"),
                  "播放队列需使用与其他图标一致的系统图标")
    XCTAssertFalse(moreButtons.contains("moreButton(icon: \"text.alignleft\")"),
                   "首个 MoreBtn 不能再打开全屏歌词")
    XCTAssertTrue(view.contains(".sheet(isPresented: $showQueue)"), "播放页需能展示队列弹层")
    XCTAssertTrue(view.contains("PlayerQueueSheet(playback: playback)"), "复用现有队列组件")

    XCTAssertTrue(header.contains("performShare()"), "顶部右侧需增加分享按钮")
    XCTAssertTrue(header.contains("square.and.arrow.up"), "分享按钮需使用系统分享图标")
    XCTAssertTrue(view.contains(".sheet(isPresented: $showShare)"), "分享面板需走现有 ShareSheet")
    XCTAssertTrue(view.contains("ShareSheet(items: [shareText])"), "复用 iOS 15 兼容分享面板")
    XCTAssertTrue(view.contains("settings.string(\"common.shareType\") == \"clipboard\""),
                  "分享行为需沿用 shareType 设置")
    XCTAssertTrue(view.contains("UIPasteboard.general.string = shareText"),
                  "剪贴板模式需复制分享文案")
    XCTAssertTrue(view.contains("download.fileName"), "分享文案需复用文件名模板")
    XCTAssertTrue(view.contains("detailPageURL()"), "分享文案需包含详情页链接")
    XCTAssertEqual(view.components(separatedBy: ".frame(width: 124)").count - 1, 2,
                   "左右占位需同步扩大以保持标题居中")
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
    XCTAssertTrue(detail.contains("detailChrome.push(title: displayName, onBack: { dismiss() })"),
                  "详情页需把标题和返回交给 shell 顶栏栈")
    XCTAssertTrue(detail.contains("detailChrome.remove(id: chromeID)"),
                  "详情页消失时只移除自己的 chrome 条目")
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

  func testArtistSearchReusesSongListLayoutAndDetail() {
    let search = source("LxMusic/Features/Search/SearchView.swift")
    let results = (search.components(separatedBy: "private var artistResults").last ?? "")
      .components(separatedBy: "private var songListResults").first ?? ""
    XCTAssertTrue(results.contains("GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 10, alignment: .top)"),
                  "艺人结果需复用歌单搜索网格参数")
    XCTAssertTrue(results.contains("spacing: 12"), "艺人结果需复用歌单行间距")
    XCTAssertTrue(results.contains("CoverArt(url: artist.img, seed: artist.id, radius: 4)"),
                  "艺人卡片需使用与歌单一致的方形封面圆角")
    XCTAssertFalse(results.contains(".frame(width: 96, height: 128)"),
                   "艺人卡片不应保留固定竖图尺寸")
    XCTAssertTrue(results.contains(".frame(maxWidth: .infinity, alignment: .leading)"),
                  "艺人名称需像歌单一样按列宽铺满")
    XCTAssertTrue(results.contains("sourceName(artist.source)"),
                  "艺人卡片需显示音源角标")
    XCTAssertTrue(results.contains("ArtistDetailView("),
                  "艺人卡片需进入艺人详情")
    XCTAssertTrue(results.contains("await viewModel.retryArtistSearch()"),
                  "艺人搜索错误页脚需重新发起整次搜索")
    XCTAssertTrue(results.contains("ForEach(Array(viewModel.artists.enumerated()), id: \\.offset)"),
                  "跨源艺人 ID 冲突时 ForEach 不应复用错乱")
    XCTAssertFalse(results.contains("Button("),
                   "艺人卡片不应显示按钮")

    let detail = (search.components(separatedBy: "struct ArtistDetailView").last ?? "")
      .components(separatedBy: "struct ArtistDescriptionSheet").first ?? ""
    XCTAssertTrue(detail.contains("private var artistTabs"), "详情 tabs 需独立实现")
    XCTAssertFalse(detail.contains(".pickerStyle(.segmented)"), "详情 tabs 不应使用系统分段控件")
    XCTAssertTrue(detail.contains(".frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40)"),
                  "详情 tabs 需固定高度，不能被内容撑高")
    XCTAssertTrue(detail.contains("Rectangle()"), "详情 tabs 需使用线条样式")
    XCTAssertFalse(detail.contains(".layoutPriority(1)"), "艺人简介不应抢占剩余高度")
    XCTAssertTrue(detail.contains("OnlineListView("), "歌曲分段需复用在线列表")
    XCTAssertTrue(detail.contains("SongListDetailView("), "专辑点击需复用歌单详情")
    XCTAssertTrue(detail.contains("ArtistAlbumSongListService("),
                  "专辑详情需通过艺人接口取歌曲，不能把专辑 ID 当歌单 ID")
    XCTAssertTrue(detail.contains("viewModel.detailLoadFailed"))
    XCTAssertTrue(detail.contains("status: viewModel.songStatus"))
    XCTAssertTrue(detail.contains("errorView:"), "歌曲分段错误页脚需使用无按钮重试文本")
    XCTAssertTrue(detail.contains("switch viewModel.albumStatus"))
    XCTAssertFalse((detail.components(separatedBy: "private var playAllButton").first ?? "").contains("Button("),
                   "艺人详情页除播放全部外不应放按钮")

    let list = source("LxMusic/Features/Components/OnlineListView.swift")
    XCTAssertTrue(list.contains("if let errorView"), "自定义错误视图需优先于按钮")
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
    XCTAssertNil(list.range(of: #"\bisMultiSelect\b"#, options: .regularExpression),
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

  func testOnlineListRowsKeepScrollViewScrollable() {
    let list = source("LxMusic/Features/Components/OnlineListView.swift")

    XCTAssertFalse(list.contains(".simultaneousGesture("),
                   "行上的 simultaneousGesture 会阻塞父 ScrollView 滚动")
    XCTAssertTrue(list.contains(".onLongPressGesture(minimumDuration: 0.35)"),
                  "长按多选需改用不阻塞滚动的 onLongPressGesture")
  }

  func testLibrarySongRowUsesTrailingDotsMenu() {
    let row = source("LxMusic/Features/Library/LibrarySongRow.swift")
    let body = row.components(separatedBy: "var body: some View").last ?? ""
    let menuSegments = body.components(separatedBy: "Menu {")

    XCTAssertTrue(row.contains("private var verticalDots"),
                   "行尾需恢复竖向三点按钮")
    XCTAssertFalse(row.contains("Image(systemName: \"play.fill\")"),
                   "左侧内容应直接点击播放，不再显示行尾播放图标")
    XCTAssertTrue(body.contains("Button(action: onPlay) {"),
                   "点击左侧内容应立即播放")
    XCTAssertFalse((menuSegments.first ?? "").contains("verticalDots"),
                   "竖向三点按钮不应包住整行内容")
    XCTAssertTrue((menuSegments.last ?? "").contains("verticalDots"),
                   "菜单应挂在行尾竖向三点按钮上")
    XCTAssertTrue(row.contains("Menu {"),
                   "行尾三点需弹出菜单")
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
    XCTAssertTrue(detail.contains("detailChrome.push(title: board.name, onBack: { dismiss() })"))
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
    XCTAssertTrue(detail.contains("detailChrome.push(title: title, onBack: { dismiss() })"))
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

  func testOnlineListUsesMobileStyleMultiSelectAndBatchMenu() {
    let list = source("LxMusic/Features/Components/OnlineListView.swift")
    XCTAssertTrue(list.contains("@State private var multiSelect = MultiSelectModel()"),
                  "歌曲列表需保存多选状态")
    XCTAssertTrue(list.contains("LongPressGesture(minimumDuration: 0.35)"),
                  "长按需进入多选模式")
    XCTAssertTrue(list.contains("multiSelect.tap(index)"),
                  "多选时点击需切换或区间选择")
    XCTAssertTrue(list.contains("MultipleModeBar("),
                  "多选时需显示单选/区间/全选/取消底栏")
    XCTAssertTrue(list.contains("onMore: openBatchMenu"),
                  "多选底栏需提供批量菜单入口")
    XCTAssertTrue(list.contains("SongMenuSheet("),
                  "批量动作需复用歌曲菜单")
    XCTAssertTrue(list.contains("selectedSongs: selectedSongs"),
                  "批量菜单需拿到已选歌曲")
    XCTAssertTrue(list.contains("isSelected:"),
                   "已选歌曲需高亮")
  }

  func testOnlineListSelectionUsesStableSongKeys() {
    let list = source("LxMusic/Features/Components/OnlineListView.swift")

    XCTAssertTrue(list.contains("@State private var selectedSongKeys: Set<OnlineSongSelectionKey> = []"),
                   "已选歌曲需按稳定 key 保存")
    XCTAssertTrue(list.contains("@State private var anchorSongKey: OnlineSongSelectionKey?"),
                   "区间选择锚点需按稳定 key 保存")
    XCTAssertTrue(list.contains("private var songKeys: [OnlineSongSelectionKey] {"),
                   "列表需提供与 songs 一一对应的稳定 key")
    XCTAssertTrue(list.contains("onlineSongSelectionKeys(songs)"),
                   "稳定 key 需区分列表中的重复歌曲")
    XCTAssertTrue(list.contains("multiSelectIndices(of: selectedSongKeys, in: songKeys)"),
                   "多选模型需接收稳定 key 映射出的下标")
    XCTAssertTrue(list.contains("multiSelectValues(at: model.selected, in: songKeys)"),
                   "稳定 key 需映射回多选模型下标")
    XCTAssertFalse(list.contains("multiSelect.selected.contains(index)"),
                   "高亮不应直接读取会漂移的下标集合")
    XCTAssertFalse(list.contains("multiSelect.selected.sorted()"),
                   "批量菜单不应直接排序会漂移的下标集合")
  }

  func testOnlineListBatchCompletionClearsStableSelection() {
    let list = source("LxMusic/Features/Components/OnlineListView.swift")
    let sheetClosure = (list.components(separatedBy: "SongMenuSheet(").last ?? "")
      .components(separatedBy: "private func").first ?? ""

    XCTAssertTrue(list.contains("onExit: exitMultiSelect"),
                  "退出多选需清空稳定 key 状态")
    XCTAssertTrue(sheetClosure.contains("exitMultiSelect()"),
                  "批量动作完成后需清空稳定 key 状态")
    XCTAssertFalse(sheetClosure.contains("multiSelect.reset()"),
                   "批量动作完成后不能只重置旧下标状态")
  }

  func testOnlineListClearsMultiSelectWhenListChanges() {
    let list = source("LxMusic/Features/Components/OnlineListView.swift")
    let songsChange = (list.components(separatedBy: ".onChange(of: songs) { _ in").last ?? "")
      .components(separatedBy: "private func songRow").first ?? ""

    XCTAssertTrue(list.contains(".onChange(of: listID) { _ in exitMultiSelect() }"),
                  "切换列表时需清空稳定 key 状态")
    XCTAssertTrue(list.contains(".onChange(of: songs) { _ in"),
                  "歌曲数据变化时需检查稳定 key 是否仍指向同一首歌")
    XCTAssertTrue(songsChange.contains("selectedSongSnapshot"),
                  "需保存已选歌曲快照以检测稳定 key 错位")
    XCTAssertTrue(songsChange.contains("exitMultiSelect()"),
                  "已选歌曲被重排或替换时需清空稳定 key 状态")
  }

  func testOnlineListLongPressGuardPreventsAccidentalPlay() {
    let list = source("LxMusic/Features/Components/OnlineListView.swift")

    XCTAssertTrue(list.contains("onLongPressGesture(minimumDuration: 0.35)"),
                  "歌曲行需提供长按入口")
    XCTAssertTrue(list.contains("enterMultiSelect(key: key)"),
                  "长按需进入多选")
    XCTAssertTrue(list.contains("guard isMultiSelectActive else"),
                  "多选激活时点击需走选择逻辑而非播放")
    XCTAssertTrue(list.contains("play(index)"),
                  "非多选状态点击仍需播放")
  }

  func testAddToPlaylistSheetIncludesPlayQueueTarget() {

    let sheet = source("LxMusic/Features/Components/SongMenuSheet.swift")
    XCTAssertTrue(sheet.contains("PlaylistTarget(id: UserLibraryStore.tempID"),
                  "添加到页面需包含播放队列目标")
    XCTAssertTrue(sheet.contains("播放队列"), "播放队列目标需有中文标题")
    XCTAssertTrue(sheet.contains("appendToQueue:"), "提交时需追加到播放队列")
    XCTAssertFalse(sheet.contains("onPlayQueue"),
                  "添加到页面不应保留独立的多选目标逻辑")
  }

  func testLibrarySongRowLeftTapPlaysWithoutOpeningMenu() {
    let row = source("LxMusic/Features/Library/LibrarySongRow.swift")
    let body = row.components(separatedBy: "var body: some View").last ?? ""

    XCTAssertTrue(body.contains("Button(action: onPlay) {"),
                   "左侧内容需直接播放")
    XCTAssertFalse(body.contains("Menu {\n        HStack(spacing: 12) {"),
                   "左侧内容不应再包在整行 Menu 中")
    XCTAssertTrue(row.contains("Button(action: onPlay)"), "播放动作需保持接线")
  }


  func testNowPlayingViewOpensSoundEffectSheet() {
    let view = source("LxMusic/Features/Player/NowPlayingView.swift")
    XCTAssertTrue(view.contains("@State private var showSoundEffect = false"),
                  "播放页需保存音效弹窗状态")
    XCTAssertTrue(view.contains("moreButton(icon: \"waveform.path.ecg\""),
                  "播放页底部需提供音效入口")
    XCTAssertTrue(view.contains("SoundEffectSheet("),
                  "音效入口需打开完整设置页")
  }

  func testArtistDetailHeaderUsesShellTitleAndTwoColumnInfo() {
    let detail = source("LxMusic/Features/Search/SearchView.swift")
      .components(separatedBy: "struct ArtistDetailView").last ?? ""
    let header = (detail.components(separatedBy: "private var artistHeader").last ?? "")
      .components(separatedBy: "private var content").first ?? ""

    XCTAssertFalse(header.contains("Text(displayName)"), "艺人名字已由 shell 标题显示，封面旁不应重复")
    XCTAssertTrue(header.contains("LazyVGrid(") && header.contains("columns: [GridItem(.flexible()), GridItem(.flexible())]"),
                  "较短的基本信息需按两列排列")
    XCTAssertTrue(header.contains("ForEach(Array(viewModel.detail.infos.enumerated()), id: \\.offset)"),
                  "基本信息仍需逐项展示")
  }

  func testArtistDescriptionIsCappedAndExpandable() {
    let detail = source("LxMusic/Features/Search/SearchView.swift")
      .components(separatedBy: "struct ArtistDetailView").last ?? ""

    XCTAssertTrue(detail.contains(".lineLimit(3)"), "艺人简介最多显示三行")
    XCTAssertTrue(detail.contains(".sheet(isPresented: $showDescription)"), "点击简介需弹出完整信息")
    XCTAssertFalse(detail.contains(".fixedSize(horizontal: false, vertical: true)"),
                   "简介不应无限制撑高 header")
    XCTAssertTrue(detail.contains("struct ArtistDescriptionSheet: View"), "完整简介需独立弹层视图")
  }

  func testArtistHeaderUsesSquareCoverAndBottomAlignedDescription() {
    let detail = source("LxMusic/Features/Search/SearchView.swift")
      .components(separatedBy: "struct ArtistDetailView").last ?? ""
    let header = (detail.components(separatedBy: "private var artistHeader").last ?? "")
      .components(separatedBy: "private var content").first ?? ""

    XCTAssertTrue(header.contains(".frame(width: 96, height: 96)"), "艺人封面需为正方形")
    XCTAssertTrue(header.contains(".frame(maxWidth: .infinity, minHeight: 96, maxHeight: 96, alignment: .leading)"),
                  "简介信息列需与封面等高")
    XCTAssertTrue(header.contains("Spacer(minLength: 0)"), "简介需贴住信息列底部")
    XCTAssertTrue(header.contains(".lineLimit(3)"), "简介仍需限制为三行")
    XCTAssertTrue(header.contains(".padding(.horizontal, 10)"), "艺人信息区左右边距需保留")
    XCTAssertTrue(header.contains(".padding(.vertical, 10)"), "艺人信息区上下边距需一致")
  }

  func testArtistTabsPinSelectionUnderlineToBottom() {
    let detail = source("LxMusic/Features/Search/SearchView.swift")
      .components(separatedBy: "struct ArtistDetailView").last ?? ""
    let tabs = (detail.components(separatedBy: "private var artistTabs").last ?? "")
      .components(separatedBy: "private func artistTab").first ?? ""

    XCTAssertTrue(tabs.contains(".frame(height: 41)"), "tabs 容器需固定为 40pt 内容加 1pt 分隔线")
    XCTAssertTrue(tabs.contains(".overlay(alignment: .bottom)"), "选中下划线需固定在 tabs 容器底部")
    XCTAssertTrue(tabs.contains("selectionUnderline"), "选中下划线需独立实现")
    XCTAssertTrue(tabs.contains("artistTab(.songs") && tabs.contains("artistTab(.albums"), "两个 tab 需等宽并列")
  }

  func testArtistSongsTabHasPlayAllButton() {
    let detail = source("LxMusic/Features/Search/SearchView.swift")
      .components(separatedBy: "struct ArtistDetailView").last ?? ""
    let songsTab = (detail.components(separatedBy: "case .songs:").last ?? "")
      .components(separatedBy: "case .albums:").first ?? ""
    let playAll = (detail.components(separatedBy: "private var playAllButton").last ?? "")
      .components(separatedBy: "private var displayName").first ?? ""

    XCTAssertTrue(songsTab.contains("playAllButton"), "歌曲 Tab 顶部需显示播放全部")
    XCTAssertTrue(playAll.contains("queue: viewModel.songs.map(MusicInfo.init(onlineSong:))"),
                  "播放全部需使用当前艺人已加载歌曲队列")
    XCTAssertTrue(playAll.contains("startingAt: 0"), "播放全部需从第一首开始")
    XCTAssertTrue(playAll.contains(".disabled(viewModel.songs.isEmpty)"), "无歌曲时播放全部需禁用")
  }

  func testDetailChromeStackPreservesChildBackButton() {
    let chrome = DetailChromeState()
    let parent = chrome.push(title: "艺人", onBack: {})
    let child = chrome.push(title: "专辑", onBack: {})

    XCTAssertEqual(chrome.title, "专辑")
    XCTAssertNotNil(chrome.onBack)

    chrome.remove(id: parent)
    XCTAssertEqual(chrome.title, "专辑")
    XCTAssertNotNil(chrome.onBack, "父页消失后不能清掉子页返回按钮")

    chrome.remove(id: child)
    XCTAssertNil(chrome.title)
    XCTAssertNil(chrome.onBack)
  }

  func testSoundEffectSheetUsesFixedHeaderOutsideScrollView() {
    let sheet = source("LxMusic/Features/Settings/PlayerSettingsGroup.swift")
      .components(separatedBy: "struct SoundEffectSheet").last ?? ""
    let body = sheet.components(separatedBy: "var body: some View").last ?? ""
      .components(separatedBy: "@EnvironmentObject private var i18n").first ?? ""

    XCTAssertFalse(body.contains("NavigationView"), "音效页不能用透明系统导航栏，滚动时会遮盖标题")
    XCTAssertTrue(body.contains("private var header"), "音效页需自绘固定标题栏")
    let headerRange = body.range(of: "header")
    let scrollRange = body.range(of: "ScrollView")
    XCTAssertNotNil(headerRange)
    XCTAssertNotNil(scrollRange)
    if let headerRange, let scrollRange {
      XCTAssertLessThan(headerRange.lowerBound, scrollRange.lowerBound,
                        "固定标题栏需位于滚动内容之前，不随内容滚动")
    }
  }
}

# Sprint 8 竖屏 fidelity 补齐 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 补齐 lx-music-mobile 竖屏界面/交互中尚未对齐的 6 组细节：抽屉品牌头与按钮、首页横滑开关、播放条三处、歌单热门标签、主题运行时效果，并全量验证。

**Architecture:** 纯逻辑 TDD（MusicNameFormatter / ThemeDecision / hotTag 解析 / 播放来源上下文）+ 既有 MVVM/Environment 注入；UI 层沿用 LxTheme token / i18n / 协议注入，尽量保持既有 init 签名兼容以零改壳装配。

**Tech Stack:** SwiftUI iOS16、UIKit 桥接（`UIScrollView` 查找、`UIApplication.perform`）、XcodeGen、XCTest。

**通用命令（工作目录 `lx-music-ios`）：**
- 生成工程：`xcodegen generate`
- 全量测试：`xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build/test-s8`
- 构建安装：`xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build/sim-s8 build && xcrun simctl install booted build/sim-s8/Build/Products/Debug-iphonesimulator/LxMusic.app && xcrun simctl launch booted com.hopedeng.lxmusic`
- 截图：`xcrun simctl io booted screenshot /tmp/s8-<name>.png`
- Android 参照根：`../lx-music-mobile/src/`（下称 M/）。

---

## File Structure

| 文件 | 职责 |
|---|---|
| Create `LxMusic/Core/Playback/MusicNameFormatter.swift` | `download.fileName` 模板格式化纯逻辑 |
| Create `LxMusic/DesignSystem/ThemeDecision.swift` | autoTheme/hideBgDark 决策纯逻辑 |
| Create `LxMusicTests/Sprint8LogicTests.swift` | 上述逻辑 + hotTag + 播放来源 TDD |
| Modify `LxMusic/Core/OnlineSources/OnlineModels.swift` | 新增 `OnlineSongListTagInfo` |
| Modify `LxMusic/Core/OnlineSources/OnlineSourceService.swift` | `songListTags` 返回新容器 + 协议签名 |
| Modify `LxMusic/Core/Playback/PlaybackController.swift` | `currentListID` 上下文，play 增可选参数 |
| Create `LxMusic/Navigation/PagerScrollConfigurator.swift` | TabView 底层 UIScrollView 横滑开关 |
| Create `LxMusic/DesignSystem/LxScreenBackground.swift` | 动态背景/静态背景图容器 + fontShadow modifier |
| Modify `LxMusic/DesignSystem/LxThemeModel.swift` | 暴露 `bgImageName` |
| Modify `LxMusic/DesignSystem/LxThemeManager.swift` | 外观联动重算主题 |
| Modify `LxMusic/Navigation/DrawerMenu.swift` | 品牌头、底部按钮、回调 |
| Modify `LxMusic/Navigation/DrawerTabShell.swift` | 回调转发、pager 配置、背景、jump 路由 |
| Modify `LxMusic/Navigation/LxPlayerBar.swift` | 标题格式、长按定位、键盘隐藏 |
| Modify `LxMusic/App/RootView.swift` | suspend 动作、jump 请求状态 |
| Modify `LxMusic/Features/Library/MineView.swift` | jump 请求消费、定位 |
| Modify `LxMusic/Features/Components/OnlineListView.swift` | ScrollViewReader 定位锚点 |
| Modify `LxMusic/Features/SongList/SongListCategoryViewModel.swift` | hotTag 分组 |
| Modify `LxMusic/Features/SongList/SongListTagDrawer.swift` | 热门组渲染 |
| Modify `LxMusic/Features/Settings/BasicSettingsGroup.swift` | 四个主题开关 + helpDesc |
| Modify `LxMusicTests/OnlineSourceServiceTests.swift`、`SongListViewModelTests.swift` | 更新 mock 签名 |
| Modify `docs/superpowers/plans/2026-11-16-agile-backlog.md` | Sprint 8 记录与 Backlog |

---

## Task 1: 纯逻辑 TDD（标题格式 / 主题决策 / hotTag / 播放来源）

**Files:**
- Create: `LxMusic/Core/Playback/MusicNameFormatter.swift`
- Create: `LxMusic/DesignSystem/ThemeDecision.swift`
- Modify: `LxMusic/Core/OnlineSources/OnlineModels.swift`（追加类型）
- Create: `LxMusicTests/Sprint8LogicTests.swift`

- [ ] **Step 1: 写失败测试** `LxMusicTests/Sprint8LogicTests.swift`

```swift
import XCTest
@testable import LxMusic

final class Sprint8LogicTests: XCTestCase {
  func testFormatNameReplacesSingerFirstThenNameOnce() {
    XCTAssertEqual(
      MusicNameFormatter.format("歌手 - 歌名", name: "晴天", singer: "周杰伦"),
      "周杰伦 - 晴天"
    )
    XCTAssertEqual(
      MusicNameFormatter.format("歌名（歌手）", name: "A歌名B", singer: "X歌手Y"),
      "A歌名B（X歌手Y）" // 先替换歌手→X歌手Y，再替换首个「歌名」→A歌名B
    )
  }
  func testFormatNameNoSingerUsesName() {
    let song = MusicInfo(id: "s1", name: "晴天", singer: "", source: "kw")
    XCTAssertEqual(MusicNameFormatter.title(template: "歌手 - 歌名", song: song), "晴天")
  }
  func testFormatNameNoIDEmpty() {
    let song = MusicInfo(id: "", name: "晴天", singer: "周杰伦", source: "kw")
    XCTAssertEqual(MusicNameFormatter.title(template: "歌名 - 歌手", song: song), "")
  }
  func testThemeDecisionAutoDarkForcesBlack() {
    XCTAssertEqual(ThemeDecision.resolvedID(requested: "green", autoTheme: true, systemDark: true), "black")
    XCTAssertEqual(ThemeDecision.resolvedID(requested: "green", autoTheme: true, systemDark: false), "green")
    XCTAssertEqual(ThemeDecision.resolvedID(requested: "blue", autoTheme: false, systemDark: true), "blue")
  }
  func testThemeDecisionHideBgDark() {
    XCTAssertTrue(ThemeDecision.hideBackgroundImage(isDarkTheme: true, hideBgDark: true))
    XCTAssertFalse(ThemeDecision.hideBackgroundImage(isDarkTheme: true, hideBgDark: false))
    XCTAssertFalse(ThemeDecision.hideBackgroundImage(isDarkTheme: false, hideBgDark: true))
  }
  func testTagInfoContainerEquatable() {
    let tag = OnlineTag(raw: ["id": .string("t1"), "name": .string("热门1")], fallbackSource: "kw")
    let info = OnlineSongListTagInfo(tags: [], hotTag: [tag])
    XCTAssertEqual(info.hotTag.map(\.name), ["热门1"])
    XCTAssertTrue(info.tags.isEmpty)
  }
}
```

- [ ] **Step 2: 运行确认失败**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -only-testing:LxMusicTests/Sprint8LogicTests -derivedDataPath build/test-s8`
Expected: 编译失败，`MusicNameFormatter` / `ThemeDecision` / `OnlineSongListTagInfo` 未定义。

- [ ] **Step 3: 实现 `MusicNameFormatter.swift`**

```swift
import Foundation

/// 复刻 M/utils/tools.ts:333-335 formatMusicName：
/// `format.replace('歌手', singer).replace('歌名', name)`，JS replace 仅首处。
enum MusicNameFormatter {
  static func format(_ template: String, name: String, singer: String) -> String {
    var result = template
    if let range = result.range(of: "歌手") {
      result.replaceSubrange(range, with: singer)
    }
    if let range = result.range(of: "歌名") {
      result.replaceSubrange(range, with: name)
    }
    return result
  }

  static func title(template: String, song: MusicInfo) -> String {
    guard !song.id.isEmpty else { return "" }
    if song.singer.isEmpty { return song.name }
    return format(template, name: song.name, singer: song.singer)
  }
}
```

- [ ] **Step 4: 实现 `ThemeDecision.swift`**

```swift
import Foundation

/// 复刻 M/theme/themes/index.ts:120-122 与 IsHideBgDark.tsx：
/// autoTheme + 系统暗色 → 强制 black；hideBgDark 仅对暗色主题生效。
enum ThemeDecision {
  static func resolvedID(requested: String, autoTheme: Bool, systemDark: Bool) -> String {
    autoTheme && systemDark ? "black" : requested
  }

  static func hideBackgroundImage(isDarkTheme: Bool, hideBgDark: Bool) -> Bool {
    isDarkTheme && hideBgDark
  }
}
```

- [ ] **Step 5: 在 `OnlineModels.swift` 末尾追加 `OnlineSongListTagInfo`**

```swift
/// M/store/songlist/state.ts TagInfo：tags（分组）与 hotTag（顶层热门列表）。
struct OnlineSongListTagInfo: Equatable {
  let tags: [OnlineTag]
  let hotTag: [OnlineTag]
}
```

- [ ] **Step 6: 运行确认通过**

Run: `xcodebuild test ... -only-testing:LxMusicTests/Sprint8LogicTests ...`
Expected: 6 用例通过。

- [ ] **Step 7: Commit**

```bash
git add LxMusic/Core/Playback/MusicNameFormatter.swift LxMusic/DesignSystem/ThemeDecision.swift LxMusic/Core/OnlineSources/OnlineModels.swift LxMusicTests/Sprint8LogicTests.swift && git commit -m "test: sprint8 pure logic for title format, theme decision and tag info"
```

---

## Task 2: hotTag 解析与热门分组（T4）

**Files:**
- Modify: `LxMusic/Core/OnlineSources/OnlineSourceService.swift:132-153, 316-323`
- Modify: `LxMusic/Features/SongList/SongListCategoryViewModel.swift:56-59, 118-133, 260-284`
- Modify: `LxMusic/Features/SongList/SongListTagDrawer.swift`
- Modify: `LxMusicTests/OnlineSourceServiceTests.swift:137-146`
- Modify: `LxMusicTests/SongListViewModelTests.swift:4-52`（FakeSongListService 为 private，需就地改签名）

- [ ] **Step 1: 写失败测试（hotTag 解析）** 在 `LxMusicTests/OnlineSourceServiceTests.swift` 追加：

```swift
  func testSongListTagsIncludesHotTag() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "songList")
      XCTAssertEqual(method, "getTags")
      return envelope(#"{"tags":[{"name":"语种","list":[{"id":"1","name":"华语"}]}],"hotTag":[{"id":"h1","name":"热门1"},{"id":"h2","name":"热门2"}],"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let info = try await service.songListTags(source: "kw")
    XCTAssertEqual(info.tags.map(\.name), ["华语"])
    XCTAssertEqual(info.hotTag.map(\.name), ["热门1", "热门2"])
  }
```

并把 `testSongListTagsFlattensGroups`（:137-146）末尾两行改为：
```swift
    let info = try await service.songListTags(source: "kw")
    XCTAssertEqual(info.tags.map(\.name), ["华语", "欧美", "其它"])
    XCTAssertTrue(info.hotTag.isEmpty)
```

- [ ] **Step 2: 运行确认失败**（返回类型仍为 `[OnlineTag]`，编译失败）。

- [ ] **Step 3: 修改 Service 与协议**

把 `OnlineSourceService.swift:132-153` 整体替换为：

```swift
  func songListTags(source: String) async throws -> OnlineSongListTagInfo {
    let value = try await invoke(
      cacheKey: "songlist-tags|\(source)",
      source: source,
      module: "songList",
      method: "getTags",
      arguments: []
    )
    let object = try objectValue(value)
    var tags: [OnlineTag] = []
    for group in object["tags"]?.arrayValue ?? [] {
      let groupObject = group.objectValue ?? [:]
      if let children = groupObject["list"]?.arrayValue, !children.isEmpty {
        tags += children.map {
          OnlineTag(raw: $0.objectValue ?? [:], fallbackSource: source)
        }
      } else {
        tags.append(OnlineTag(raw: groupObject, fallbackSource: source))
      }
    }
    let hotTag = (object["hotTag"]?.arrayValue ?? []).map {
      OnlineTag(raw: $0.objectValue ?? [:], fallbackSource: source)
    }
    return OnlineSongListTagInfo(tags: tags, hotTag: hotTag)
  }
```

把协议 `OnlineSongListProviding`（:318）改为：
```swift
  func songListTags(source: String) async throws -> OnlineSongListTagInfo
```

- [ ] **Step 4: 修改 VM 分组逻辑**

`SongListCategoryViewModel.swift`：
- `:58-59` 之后新增 `@Published private(set) var hotTags: [OnlineTag] = []`
- `:124` 改为：`let info = try await service.songListTags(source: source); tags = info.tags; hotTags = info.hotTag; rebuildTagGroups()`
- `:262` 改为同样三行（在 `loadTags()` 内）
- `:163-176 selectSource` 内 `tags = []` 后补 `hotTags = []`
- `:269-284` 方法整体替换为按顺序插入热门组（热门组 name 用哨兵 `__hot__`，由 View 本地化）：

```swift
  /// 分组顺序对齐 M/TagList/List.tsx:36-49：热门（可选）→ 按 parent_name 分组。
  private func rebuildTagGroups() {
    var groups: [TagGroup] = []
    var indexByName: [String: Int] = [:]
    if !hotTags.isEmpty {
      groups.append(TagGroup(name: "__hot__", tags: hotTags))
      indexByName["__hot__"] = 0
    }
    for tag in tags {
      let parent = tag.raw["parent_name"]?.stringValue ?? ""
      if let index = indexByName[parent] {
        groups[index].tags.append(tag)
      } else {
        indexByName[parent] = groups.count
        groups.append(TagGroup(name: parent, tags: [tag]))
      }
    }
    tagGroups = groups
  }
```

- [ ] **Step 5: 修改 Drawer 渲染热门组**

`SongListTagDrawer.swift` 的 `ForEach(groups)` 内分组标题改为：

```swift
          ForEach(groups) { group in
            let title = group.name == "__hot__" ? i18n.t("songlist_tag_hot") : group.name
            if !title.isEmpty {
              Text(title)
                .font(.system(size: 15))
                .foregroundColor(themeManager.color("c-font-label"))
                .padding(.top, 15)
                .padding(.bottom, 10)
            }
            SearchFlowLayout(spacing: 10, lineSpacing: 10) {
              ForEach(group.tags) { tag in
                tagButton(name: tag.name, id: tag.id)
              }
            }
          }
```

并修正文件头注释（删掉 hotTag backlog 那两行）。

- [ ] **Step 6: 更新 mock 签名** `LxMusicTests/SongListViewModelTests.swift` 的 `FakeSongListService`：
  - `:6` 后新增 `var hotTagHandler: (String) -> [OnlineTag] = { _ in [] }`
  - `:52` 改为：
```swift
  func songListTags(source: String) async throws -> OnlineSongListTagInfo {
    OnlineSongListTagInfo(
      tags: try await tagsHandler(source),
      hotTag: hotTagHandler(source)
    )
  }
```
  - `rebuildTagGroups` 用 `__hot__` 哨兵，测试新增热门组用例：
```swift
  func testTagGroupsIncludeHotGroupFirst() async {
    let service = FakeSongListService()
    service.tagsHandler = { _ in [OnlineTag(raw: ["id": .string("1"), "name": .string("华语"), "parent_name": .string("语种")], fallbackSource: "kw")] }
    service.hotTagHandler = { _ in [OnlineTag(raw: ["id": .string("h1"), "name": .string("热门1")], fallbackSource: "kw")] }
    let vm = SongListCategoryViewModel(service: service, source: "kw", defaults: SuiteDefaults())
    await vm.load()
    XCTAssertEqual(vm.tagGroups.map(\.name), ["__hot__", "语种"])
    XCTAssertEqual(vm.tagGroups.first?.tags.map(\.id), ["h1"])
  }
```
  （`SuiteDefaults()` 若不可见用 `UserDefaults(suiteName: #file)!` 代替。）

- [ ] **Step 7: 运行全量测试确认通过**

Run: `xcodebuild test ... -derivedDataPath build/test-s8`
Expected: 0 failures（用例数 +1）。

- [ ] **Step 8: Commit** `git commit -m "feat: expose hotTag and render hot group in songlist drawer"`

---

## Task 3: 抽屉品牌头与底部按钮（T1）

**Files:**
- Modify: `LxMusic/Navigation/DrawerMenu.swift`
- Modify: `LxMusic/Navigation/DrawerTabShell.swift`
- Modify: `LxMusic/App/RootView.swift`

- [ ] **Step 1: 改造 `DrawerMenu.swift`**

在 `selected` / `onSelect` 后新增：
```swift
  let onBackHome: () -> Void
  let onExit: () -> Void
```
把 `:48-58` 头部替换为：
```swift
      VStack(spacing: 8) {
        Image(systemName: "music.note")
          .font(.system(size: 28, weight: .semibold))
          .foregroundColor(themeManager.color("c-primary-dark-100-alpha-300"))
        Text("LX Music")
          .font(.system(size: 28, weight: .bold))
          .foregroundColor(themeManager.color("c-primary-dark-100-alpha-300"))
      }
      .frame(maxWidth: .infinity)
      .padding(.top, 40)
      .padding(.bottom, 50)
      .background(themeManager.color("c-primary-light-700-alpha-500"))
```
把 `:93 Spacer()` 替换为（放在 List 之后、VStack 内）：
```swift
      Spacer()

      if settings.bool("common.showBackBtn") {
        drawerAction(icon: "house", title: i18n.t("back_home"), action: onBackHome)
      }
      if settings.bool("common.showExitBtn") {
        drawerAction(icon: "rectangle.portrait.and.arrow.right", title: i18n.t("nav_exit"), action: onExit)
      }
```
新增 `@EnvironmentObject private var settings: LxSettings`；新增私有方法：
```swift
  private func drawerAction(icon: String, title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 14) {
        Image(systemName: icon)
          .font(.system(size: 16, weight: .medium))
          .frame(width: 22)
        Text(title)
          .font(.system(size: 15))
        Spacer()
      }
      .foregroundColor(themeManager.color("c-font"))
      .padding(.horizontal, 28)
      .padding(.vertical, 12)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
```

- [ ] **Step 2: `DrawerTabShell.swift` 转发回调**

在 `let onOpenQueue` 后新增：
```swift
  let onBackHome: () -> Void
  let onExit: () -> Void
```
init 签名增两参并赋值。把 `:62-65` DrawerMenu 构造改为：
```swift
        DrawerMenu(
          selected: selectedTab,
          onSelect: { tab in
            lastTabRaw = tab.rawValue
            setDrawer(open: false)
          },
          onBackHome: {
            setDrawer(open: false)
            onBackHome()
          },
          onExit: {
            setDrawer(open: false)
            onExit()
          }
        )
```

- [ ] **Step 3: `RootView.swift` 实现返回桌面**

新增 `@State private var showExitConfirm = false`；`DrawerTabShell` 构造补：
```swift
      onBackHome: { AppBackHome.request() },
      onExit: { showExitConfirm = true }
```
新增 alert（放在现有 `.alert("出错了"...)` 之后）：
```swift
    .alert(i18nExitTip, isPresented: $showExitConfirm) {
      Button(i18nConfirm, role: .destructive) { AppBackHome.request() }
      Button("取消", role: .cancel) {}
    }
```
在 RootView 内新增 `@EnvironmentObject private var i18n: LxI18n` 并计算：
```swift
  private var i18nExitTip: String { i18n.t("exit_app_tip") }
  private var i18nConfirm: String { i18n.t("list_remove_tip_button") }
```
新建 `LxMusic/Core/Utility/AppBackHome.swift`：
```swift
import Foundation

/// iOS 无「退出应用」公开 API；按 Sprint 8 裁定用私有 selector 退到后台，
/// 与 TrollStore 自用分发匹配；不强杀、不调用 exit(0)。
enum AppBackHome {
  static func request() {
    UIApplication.shared.perform(Selector(("suspend")))
  }
}
```
（需 `import UIKit`；把 `import Foundation` 改为 `import UIKit`。）

- [ ] **Step 4: 构建确认**

Run: `xcodegen generate && xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build/sim-s8 build`
Expected: BUILD SUCCEEDED。

- [ ] **Step 5: Commit** `git commit -m "feat: align drawer brand header and back/exit actions"`

---

## Task 4: 首页横滑开关（T2）

**Files:**
- Create: `LxMusic/Navigation/PagerScrollConfigurator.swift`
- Modify: `LxMusic/Navigation/DrawerTabShell.swift:114`

- [ ] **Step 1: 先验证模拟器层级**（手动一次性，命令）：

```bash
xcrun simctl launch booted com.hopedeng.lxmusic
# 用 Xcode View Debugger 或在代码临时 print(UIScreen...)；本计划采用遍历实现，构建后截图验证横滑。
```

- [ ] **Step 2: 创建配置器** `LxMusic/Navigation/PagerScrollConfigurator.swift`：

```swift
import SwiftUI

/// 复刻 M/Main.tsx:253-275 的 scrollEnabled 语义：只禁用户横滑，
/// TabView 的 selection 程序化切换不受影响。SwiftUI TabView(.page) 底层为 UIScrollView。
struct PagerScrollConfigurator: UIViewRepresentable {
  let enabled: Bool

  func makeUIView(context: Context) -> UIView {
    let view = UIView(frame: .zero)
    view.isHidden = true
    return view
  }

  func updateUIView(_ uiView: UIView, context: Context) {
    DispatchQueue.main.async {
      guard let pager = Self.findPager(from: uiView) else { return }
      pager.isScrollEnabled = enabled
    }
  }

  /// 从自身 superview 向上找到承载 TabView 的容器，再向下递归找可横向分页的 UIScrollView。
  private static func findPager(from view: UIView) -> UIScrollView? {
    var candidate: UIView? = view.superview
    while let current = candidate {
      if let pager = descend(from: current) { return pager }
      candidate = current.superview
    }
    return nil
  }

  private static func descend(from view: UIView) -> UIScrollView? {
    for sub in view.subviews {
      if let scroll = sub as? UIScrollView,
         scroll.isPagingEnabled || scroll.contentSize.width > scroll.bounds.width {
        return scroll
      }
      if let found = descend(from: sub) { return found }
    }
    return nil
  }
}
```

- [ ] **Step 3: 接入 `DrawerTabShell.swift`**

在 `.tabViewStyle(.page(indexDisplayMode: .never))` 之后追加：
```swift
        .background(
          PagerScrollConfigurator(enabled: settings.bool("common.homePageScroll"))
            .frame(width: 0, height: 0)
        )
```

- [ ] **Step 4: 构建 + 模拟器验证**

Run: `xcodegen generate && xcodebuild ... build && xcrun simctl install ... && xcrun simctl launch ...`
手动：设置页关「首页页面可滑动」→ 回首页左右拖应无效；抽屉切 Tab 仍有效；再开恢复。
Expected: 两种状态行为符合 Android 语义；各 Tab 内纵向滚动仍正常。

- [ ] **Step 5: Commit** `git commit -m "feat: honor common.homePageScroll on pager"`

---

## Task 5: 播放条三处对齐（T3）

**Files:**
- Modify: `LxMusic/Core/Playback/PlaybackController.swift`
- Modify: `LxMusic/Navigation/LxPlayerBar.swift`
- Modify: `LxMusic/Features/Components/OnlineListView.swift`
- Modify: `LxMusic/Features/Library/MineView.swift`
- Modify: `LxMusic/Navigation/DrawerTabShell.swift`
- Modify: `LxMusic/App/RootView.swift`
- Modify: `LxMusicTests/Sprint8LogicTests.swift`

- [ ] **Step 1: 写失败测试（播放来源上下文）** 在 `LxMusicTests/PlaybackControllerTests.swift`（已有 `FakePlayer`/`FakeSource`/`SuiteDefaults` 等可见 fakes，参照该文件现有 `makeController` 写法）追加：

```swift
  func testPlayContextCapturesListID() async {
    let controller = makeController()
    let song = MusicInfo(id: "s1", name: "N", singer: "S", source: "kw")
    controller.play(queue: [song], startingAt: 0, listID: "love")
    XCTAssertEqual(controller.currentListID, "love")
    controller.play(queue: [song], startingAt: 0)
    XCTAssertNil(controller.currentListID)
  }
```
（`makeController()` 名称以该文件实际 helper 为准；若无则用文件中 `PlaybackController(player: FakePlayer(), sources: FakeSource(), defaults: SuiteDefaults(), ...)` 的现有构造方式。）

- [ ] **Step 2: 运行确认失败**（`currentListID` 未定义，且 `play` 无 listID 参数）。

- [ ] **Step 3: `PlaybackController` 增加上下文**

在 `@Published private(set) var currentIndex: Int?` 后加：
```swift
  /// 当前播放来源列表 id（对齐 Android playMusicInfo.listId；nil=临时/未知来源）。
  @Published private(set) var currentListID: String?
```
把 `func play(queue: [MusicInfo], startingAt index: Int)` 改为：
```swift
  func play(queue: [MusicInfo], startingAt index: Int, listID: String? = nil) {
    guard !queue.isEmpty else { return }
    self.queue = queue
    self.currentListID = listID
    playedList = []
    currentIndex = min(max(index, 0), queue.count - 1)
    loadAndPlayCurrent()
  }
```
（`play(_:)` 与 `playSingle` 内部调用保持默认 nil 即可；`playNext` 不改 currentListID——切歌仍在原列表内。）

- [ ] **Step 4: 调用点传 listID**

- `MineView.swift:171`：`playback.play(queue: activeSongs, startingAt: index, listID: activeListID)`
- `OnlineListView.swift handleTap`：
```swift
    if settings.bool("list.isClickPlayList") {
      playback.play(
        queue: songs.map(MusicInfo.init(onlineSong:)),
        startingAt: index,
        listID: listID
      )
    }
```
- `OnlineListView` 已有 `listID` 参数（我的列表传 activeListID，在线页为 nil），歌单/榜单详情调用处若已传 `listID: "songlist__..."` 则自动生效；无则保持 nil（临时队列）。
- `SongMenuSheet.swift:158` 批量播放、PlayerQueueSheet.swift:43 保持默认 nil。

- [ ] **Step 5: `LxPlayerBar` 标题/长按/键盘**

在 `LxPlayerBar` 内新增：
```swift
  let onJumpList: (() -> Void)?
  @State private var keyboardShown = false
```
把 `body` 的 `if let current = player.current {` 改为（外面包 Group 以便挂通知）：
```swift
  var body: some View {
    Group {
      if settings.bool("common.autoHidePlayBar") && keyboardShown {
        EmptyView()
      } else if let current = player.current {
```
把 `:26-35` 两行 Text 替换为：
```swift
            Text(MusicNameFormatter.title(
              template: settings.string("download.fileName").isEmpty ? "歌名 - 歌手" : settings.string("download.fileName"),
              song: current
            ))
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(themeManager.color("c-font-label"))
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onLongPressGesture(minimumDuration: 0.4) {
              if playback.currentListID != nil { onJumpList?() }
            }
```
封面长按为可选增强，本 Sprint 只给标题/整条加手势（对齐 Android Title.tsx + S2 互斥手势教训）。
把 `:52 .onTapGesture(perform: onTap)` 改为互斥组合以保证长按不落穿播放页：
```swift
        .gesture(
          LongPressGesture(minimumDuration: 0.4)
            .onEnded { _ in if playback.currentListID != nil { onJumpList?() } }
            .exclusively(before: TapGesture().onEnded { onTap() })
        )
```
标题区只保留单行 Text 显示，不另加手势（避免重复触发）。
在 `Group` 闭合后（`body` 末尾）挂键盘通知：
```swift
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardShown = true }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardShown = false }
  }
```

- [ ] **Step 6: `OnlineListView` 增加定位锚点**

新增参数：
```swift
  /// 外部请求跳转到指定 index（一次性 token 变化时触发）
  var jumpToIndex: Int? = nil
```
把 `ScrollView` 内 `LazyVStack` 包进 `ScrollViewReader`：
```swift
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing: 0) {
            ...
          }
        }
        .modifier(OptionalRefresh(onRefresh: onRefresh))
        .onChange(of: jumpToIndex) { target in
          guard let target, songs.indices.contains(target) else { return }
          withAnimation { proxy.scrollTo(target, anchor: .center) }
        }
      }
```
（用 `id: \.offset` 作为 ForEach id，故 `proxy.scrollTo(index)` 与行 id 一致。）

- [ ] **Step 7: `MineView` 消费 jump 请求**

新增：
```swift
  /// 来自 PlayerBar 长按的定位请求（token 递增触发）
  var jumpRequest: Int = 0
```
在 `.onAppear` 之后加：
```swift
    .onChange(of: jumpRequest) { _ in
      guard let listID = playback.currentListID, listID != UserLibraryStore.tempID else { return }
      if listID != activeListID { activeListID = listID }
      jumpIndex = playback.currentIndex ?? -1
      if activeListID == listID {
        Task {
          try? await Task.sleep(nanoseconds: 200_000_000)
          jumpTarget = playback.currentIndex
        }
      }
    }
```
需新增 `@State private var jumpTarget: Int?`，并把 `OnlineListView(... listID: activeListID)` 补 `jumpToIndex: jumpTarget`。

- [ ] **Step 8: 路由（DrawerTabShell + RootView）**

`DrawerTabShell` 新增：
```swift
  var jumpListRequest: Int = 0
```
在 `LxPlayerBar(... onTap: onOpenPlayer)` 补 `onJumpList: { onJumpList?() }`；
`let onJumpList: () -> Void` 加入 init 并赋值。
把 MineView 构造补 `jumpRequest: jumpListRequest`。

`DrawerTabShell` 在 `LxPlayerBar` 构造处把 `onJumpList` 包一层切 Tab：
```swift
        onJumpList: {
          lastTabRaw = LxNavTab.love.rawValue
          onJumpList()
        }
```
`RootView` 新增 `@State private var jumpListToken = 0`，`DrawerTabShell` 构造补：
```swift
      onJumpList: { jumpListToken += 1 },
      jumpListRequest: jumpListToken
```
（`lastTabRaw` 仅在 `DrawerTabShell` 内可见，故切 Tab 逻辑留在壳内，RootView 只递增 token。）

- [ ] **Step 9: 构建 + 模拟器验证**

Run: `xcodegen generate && xcodebuild ... build && xcrun simctl install ... && xcrun simctl launch ...`
手动：播放「我的列表」歌曲 → 长按播放条标题 → 应切到我的列表并定位高亮；键盘弹出（设置页输入）→ 播放条隐藏。

- [ ] **Step 10: 全量测试 + Commit**

Run: `xcodebuild test ... -derivedDataPath build/test-s8`
Expected: 0 failures。
Commit: `git commit -m "feat: align player bar title, long-press jump and auto hide"`

---

## Task 6: 主题运行时效果（T5）

**Files:**
- Modify: `LxMusic/DesignSystem/LxThemeModel.swift`
- Modify: `LxMusic/DesignSystem/LxThemeManager.swift`
- Create: `LxMusic/DesignSystem/LxScreenBackground.swift`
- Modify: `LxMusic/Features/Settings/BasicSettingsGroup.swift`
- Modify: `LxMusic/Navigation/DrawerTabShell.swift`

- [ ] **Step 1: 暴露 bgImageName**

`LxThemeModel.swift` 的 `LxActiveTheme` 加字段：
```swift
  let bgImageName: String?
```
`init(raw:)` 中 `isDark = raw.isDark` 后补：
```swift
    let bg = raw.config.extInfo["bg-image"] ?? ""
    bgImageName = bg.isEmpty ? nil : bg
```

- [ ] **Step 2: ThemeManager 外观联动**

`LxThemeManager.swift` 新增 `@Published private(set) var effectiveID: String`；init 末尾：
```swift
    effectiveID = ThemeDecision.resolvedID(
      requested: settings.string("theme.id"),
      autoTheme: settings.bool("common.isAutoTheme"),
      systemDark: false
    )
```
新增：
```swift
  func systemAppearanceChanged(isDark: Bool) {
    isDarkSystem = isDark
    let requested = settings.string("theme.id")
    let resolved = ThemeDecision.resolvedID(
      requested: requested,
      autoTheme: settings.bool("common.isAutoTheme"),
      systemDark: isDark
    )
    effectiveID = resolved
    if let raw = LxThemeCatalog.raw(id: resolved) ?? LxThemeCatalog.raw(id: "green") {
      active = LxActiveTheme(raw: raw)
    }
  }

  func settingsChanged() {
    systemAppearanceChanged(isDark: isDarkSystem)
  }

  private var isDarkSystem = false
```
`apply(id:)` 保持写 `theme.id`，并改为调用 `systemAppearanceChanged(isDark: isDarkSystem)`（避免手动主题被 auto 覆盖）。
`color()` 不变（active 已重算）。

- [ ] **Step 3: 新建 `LxScreenBackground.swift`**

```swift
import SwiftUI

/// 复刻 M/components/PageContent.tsx:55-76：
/// dynamicBg 开启且有播放封面 → 模糊封面 + c-content-background 0.76 遮罩；
/// 否则主题 bg-image（hideBgDark 且暗色主题时隐藏）→ 现有渐变兜底。
struct LxScreenBackground: View {
  @ObservedObject var player: PlayerEngine
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    ZStack {
      themeManager.color("c-app-background").ignoresSafeArea()
      if settings.bool("theme.dynamicBg"),
         let url = player.current?.picUrl, !url.isEmpty,
         let parsed = URL(string: url) {
        AsyncImage(url: parsed) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
              .blur(radius: 18)
              .overlay(themeManager.color("c-content-background").opacity(0.76))
          }
        }
        .ignoresSafeArea()
      } else if let name = themeManager.active.bgImageName,
                !ThemeDecision.hideBackgroundImage(
                  isDarkTheme: themeManager.active.isDark,
                  hideBgDark: settings.bool("theme.hideBgDark")
                ),
                let image = UIImage(named: name) {
        Image(uiImage: image)
          .resizable().scaledToFill()
          .overlay(themeManager.color("c-main-background").opacity(0.5))
          .ignoresSafeArea()
      }
    }
  }
}

/// 复刻 M/store/theme/hook.ts useTextShadow + common/Text.tsx：
/// c-primary-dark-300-alpha-800 / offset(0.2,0.2) / radius 2。
struct LxFontShadow: ViewModifier {
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager

  func body(content: Content) -> some View {
    if settings.bool("theme.fontShadow") {
      content.shadow(
        color: themeManager.color("c-primary-dark-300-alpha-800"),
        radius: 2,
        x: 0.2,
        y: 0.2
      )
    } else {
      content
    }
  }
}

extension View {
  func lxFontShadow() -> some View { modifier(LxFontShadow()) }
}
```

- [ ] **Step 4: 接入壳**

`DrawerTabShell.mainContent` 的 `.background(themeManager.color("c-app-background")...)` 替换为：
```swift
    .background(LxScreenBackground(player: container.player).ignoresSafeArea())
    .modifier(LxFontShadow())
```
`DrawerTabShell.body` 追加：
```swift
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
      themeManager.systemAppearanceChanged(isDark: UITraitCollection.current.userInterfaceStyle == .dark)
    }
    .environment(\.colorScheme, appearanceColorScheme)
```
（更稳的做法：在 `RootView` 用 `@Environment(\.colorScheme)` `@State` + `.onChange` 调 `themeManager.systemAppearanceChanged`；实施时择一，保证系统亮暗切换能触发。）

- [ ] **Step 5: BasicSettingsGroup 补四开关**

在 `:25 alwaysKeepStatusbarHeight` 行改为：
```swift
      LxCheckRow(
        title: i18n.t("setting_basic_always_keep_statusbar_height"),
        key: "common.alwaysKeepStatusbarHeight",
        tip: i18n.t("setting_basic_always_keep_statusbar_height_tip")
      )
```
在 `ThemeGridPicker()` 之前插入：
```swift
      LxCheckRow(title: i18n.t("setting_basic_theme_auto_theme"), key: "common.isAutoTheme")
      LxCheckRow(title: i18n.t("setting_basic_theme_dynamic_bg"), key: "theme.dynamicBg")
      LxCheckRow(title: i18n.t("setting_basic_theme_font_shadow"), key: "theme.fontShadow")
      LxCheckRow(title: i18n.t("setting_basic_theme_hide_bg_dark"), key: "theme.hideBgDark")
```

- [ ] **Step 6: 构建 + 模拟器截图**

Run: `xcodegen generate && xcodebuild ... build && xcrun simctl install ... && xcrun simctl launch ...`
截图：`/tmp/s8-drawer.png`（品牌头）、`/tmp/s8-theme.png`（四开关）、`/tmp/s8-dynamic.png`（播放后动态背景）。
Expected: 主题切换即时生效；动态背景随播放封面变化；字体阴影可见。

- [ ] **Step 7: 全量测试 + Commit**

Run: `xcodebuild test ... -derivedDataPath build/test-s8`
Commit: `git commit -m "feat: apply theme runtime effects and basic toggles"`

---

## Task 7: 收尾验证 / 回归 / Backlog / IPA

**Files:** Modify `docs/superpowers/plans/2026-11-16-agile-backlog.md`

- [ ] **Step 1: 全量测试**：`xcodebuild test ... -derivedDataPath build/test-s8`，Expected 0 failures（447 + Task1/2/5 新增）。
- [ ] **Step 2: 构建安装 + 逐屏截图**（均 `simctl io booted screenshot` 并 Read 验证）：
  - s8-f1-drawer.png（抽屉 LX Music 头 + 底部按钮）
  - s8-f2-hot.png（歌单分类抽屉热门组）
  - s8-f3-theme.png（设置四开关）
  - s8-f4-bar.png（播放条单行标题）
  - s8-f5-jump.png（长按定位到我的列表）
- [ ] **Step 3: Release IPA**：
```bash
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/release CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
mkdir -p build/ipa/Payload && cp -R build/release/Build/Products/Release-iphoneos/LxMusic.app build/ipa/Payload/
cd build/ipa && zip -qry ../../LxMusic-unsigned.ipa Payload
shasum -a 256 ../LxMusic-unsigned.ipa
```
- [ ] **Step 4: Backlog 追加** Sprint 8 节：T1–T6 要点、测试数、截图、IPA size/sha、回顾、Backlog（横屏布局、tempPlayList、罗马音、全局字号、本地元数据、深链等）。
- [ ] **Step 5: Commit** `git commit -m "feat: sprint 8 wrap-up and verification"`

---

## Self-Review（写完后执行）

1. **Spec 覆盖**：T1 抽屉→Task3；T2 横滑→Task4；T3 播放条三处→Task5；T4 hotTag→Task2；T5 主题→Task6；T6 验证→Task7。无遗漏。
2. **占位符扫描**：无 TBD/TODO；Task5 Step1 引用 `FakeAudioPlayer` 等命名需以 `PlaybackControllerTests.swift` 实际可见性为准，若不可见则在该测试文件内定义（已在步骤中说明）。
3. **类型一致性**：`OnlineSongListTagInfo` 在 Task1 定义、Task2 使用一致；`currentListID` 在 Task5 定义、同任务使用；`MusicNameFormatter.title` / `ThemeDecision` 签名跨任务一致。

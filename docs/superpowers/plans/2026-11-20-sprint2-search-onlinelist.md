# Sprint 2 搜索 + OnlineList Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 复刻 Android 通用在线歌曲列表组件 OnlineList（行布局/音质徽章/多选/菜单/分页）与搜索页（音源下拉/类型 tab/联想浮层/热搜历史胶囊/结果）。

**Architecture:** 新建可复用 `OnlineListView`（S3/S4 复用）。纯逻辑（徽章判定、多选区间）TDD。搜索页重建为 Android 布局，结果区复用 OnlineListView（单曲）/歌单网格（歌单）。菜单动作装配现有 playback/library。

**Tech Stack:** SwiftUI iOS16、XCTest、现有 OnlineSourceService/PlaybackController/UserLibraryStore。

**权威参考（Android，相对 lx-music-mobile/src/）：**
- 行布局：`components/OnlineList/ListItem.tsx`（行高54、无封面、序号宽38色c-300字号13、歌名15、二行徽章→源→歌手·专辑字号11色c-500、时长12色c-250、⋮图标12色c-350）
- 徽章：`components/common/Badge.tsx`（纯文字无背景框字号9，secondary=c-badge-secondary/tertiary=c-badge-tertiary）；判定 `ListItem.tsx:15-30`（_qualitys.flac24bit→24bit；flac/ape→SQ；320k→HQ）
- 多选：`OnlineList/List.tsx:122-175` + `MultipleModeBar.tsx`（底栏高40：单选/区间/全选/取消；区间锚点闭区间；批量经⋮菜单）
- 菜单：`OnlineList/ListMenu.tsx:58-67`（播放/稍后播放/添加到.../分享歌曲/歌曲详情页/清理缓存/不喜欢）
- 分页：`List.tsx:177-255`（onEndReached 自动加载、footer 加载中/到底啦/失败重试）
- 搜索：`screens/Home/Views/Search/`（HeaderBar 音源下拉+输入框；SearchTypeSelector 歌曲/歌单 tab；TipList 联想 debounce500 浮层行高36；BlankView 热搜/历史胶囊流式、历史长按删+橡皮擦清全部）

**iOS 现有 API：**
- `OnlineSourceService.search(source:text:page:limit:)→OnlineSearchResult`、`.tipSearch(keyword:)→[String]`、`.hotSearch(source:)→[String]`、`.songListSearch(...)→OnlineSongListResult`
- `OnlineSong.raw["_qualitys"]`（JSONValue.objectValue）含音质键；`MusicInfo(onlineSong:)`
- `PlaybackController.playSingle(_:)`/`.playNext(_:)`/`.play(queue:startingAt:)`；`UserLibraryStore.playlists`/`.add(_:to:)`/`.toggleLove(_:)`
- 主题 `LxThemeManager.color(token:)`；i18n `LxI18n.t(_:)`；设置 `LxSettings.bool("list.isShowSource"/"list.isShowAlbumName"/"list.isShowInterval")`

**构建/测试命令：** destination 'platform=iOS Simulator,name=iPhone 16 Pro'，timeout 600000。每 Task 提交。

---

### Task 1: 徽章判定 + 多选区间逻辑（TDD）

**Files:**
- Create: `LxMusic/Features/Components/LxSongBadge.swift`
- Create: `LxMusic/Features/Components/MultiSelectModel.swift`
- Test: `LxMusicTests/OnlineListLogicTests.swift`

- [ ] **Step 1: 写失败测试**

```swift
import XCTest
@testable import LxMusic

final class OnlineListLogicTests: XCTestCase {
  private func q(_ keys: [String]) -> [String: JSONValue] {
    var obj: [String: JSONValue] = [:]
    for k in keys { obj[k] = .bool(true) }
    return ["_qualitys": .object(obj)]
  }
  func testBadge24bit() { XCTAssertEqual(LxQualityBadge.from(q(["flac24bit","flac","320k"])), .bit24) }
  func testBadgeSQ() { XCTAssertEqual(LxQualityBadge.from(q(["flac","320k"])), .sq) }
  func testBadgeHQ() { XCTAssertEqual(LxQualityBadge.from(q(["320k","128k"])), .hq) }
  func testBadgeNone() { XCTAssertEqual(LxQualityBadge.from(q(["128k"])), LxQualityBadge.none) }

  func testMultiSelectToggle() {
    var m = MultiSelectModel()
    m.tap(2); XCTAssertTrue(m.selected.contains(2))
    m.tap(2); XCTAssertFalse(m.selected.contains(2))
  }
  func testMultiSelectRange() {
    var m = MultiSelectModel()
    m.tap(2)              // 锚点 2
    m.rangeMode = true
    m.tap(5)              // 闭区间 2...5
    XCTAssertEqual(m.selected, Set([2,3,4,5]))
  }
  func testSelectAllToggle() {
    var m = MultiSelectModel()
    m.toggleSelectAll(count: 3)
    XCTAssertEqual(m.selected, Set([0,1,2]))
    m.toggleSelectAll(count: 3)
    XCTAssertTrue(m.selected.isEmpty)
  }
}
```
（若 JSONValue 无 `.bool`/`.object` 构造器，按实际 API 调整构造方式，保持语义。）

- [ ] **Step 2: 运行验证失败**

Run: `xcodebuild test ... -only-testing:LxMusicTests/OnlineListLogicTests`
Expected: FAIL

- [ ] **Step 3: 实现**

`LxSongBadge.swift`：
```swift
import Foundation
enum LxQualityBadge: Equatable {
  case bit24, sq, hq, none
  static func from(_ raw: [String: JSONValue]) -> LxQualityBadge {
    let q = raw["_qualitys"]?.objectValue ?? [:]
    func has(_ k: String) -> Bool { if let v = q[k] { return !v.isNull } ; return false }
    if has("flac24bit") { return .bit24 }
    if has("flac") || has("ape") { return .sq }
    if has("320k") { return .hq }
    return .none
  }
  var text: String { switch self { case .bit24: return "24bit"; case .sq: return "SQ"; case .hq: return "HQ"; case .none: return "" } }
  var isSecondary: Bool { self == .bit24 || self == .sq }
}
```
（JSONValue 若无 isNull，用 `!= .null` 或实际 API 判空。）

`MultiSelectModel.swift`：
```swift
import Foundation
struct MultiSelectModel {
  var selected: Set<Int> = []
  var anchor: Int?
  var rangeMode = false
  var isActive: Bool { !selected.isEmpty || rangeMode }
  mutating func tap(_ index: Int) {
    if rangeMode, let a = anchor {
      if a == index { selected.removeAll() }
      else { selected.formUnion(min(a,index)...max(a,index)) }
    } else {
      if selected.contains(index) { selected.remove(index) } else { selected.insert(index) }
      anchor = index
    }
  }
  mutating func toggleSelectAll(count: Int) {
    if selected.count == count { selected.removeAll() }
    else { selected = Set(0..<count) }
  }
  mutating func reset() { selected.removeAll(); anchor = nil; rangeMode = false }
}
```

- [ ] **Step 4: 运行验证通过**

Run: `xcodebuild test ... -only-testing:LxMusicTests/OnlineListLogicTests`
Expected: PASS（7 用例）

- [ ] **Step 5: Commit**

```bash
git add LxMusic/Features/Components/LxSongBadge.swift LxMusic/Features/Components/MultiSelectModel.swift LxMusicTests/OnlineListLogicTests.swift
git commit -m "feat: add quality badge and multi-select range logic"
```

---

### Task 2: OnlineListView 通用组件

**Files:**
- Create: `LxMusic/Features/Components/OnlineListView.swift`
- Create: `LxMusic/Features/Components/OnlineSongRow.swift`
- Create: `LxMusic/Features/Components/SongMenuSheet.swift`
- Create: `LxMusic/Features/Components/MultipleModeBar.swift`

复刻 ListItem 行布局（无封面、序号/歌名/二行徽章·源·歌手·专辑/时长/⋮），多选底栏，⋮菜单，分页 footer。

- [ ] **Step 1: OnlineSongRow**

按规格：HStack{ 序号 Text(index+1) 宽38 居中 字号13 色 c-300；VStack(leading){ 歌名 字号15 单行；HStack{ 徽章 Text(字号9 色 c-badge-secondary/tertiary)→源徽章(受 isShowSource)→歌手·专辑(受 isShowAlbumName) 字号11 色 c-500 } }；时长(受 isShowInterval) 字号12 色 c-250；⋮按钮 dots-vertical 字号12 色 c-350 }。行高约54。多选选中背景 c-primary-background-hover。**无当前播放高亮**（与 Android 一致）。点击/长按回调外抛。

- [ ] **Step 2: MultipleModeBar**

底部悬浮条高40：单选/区间（互斥，激活背景 c-button-background）/全选·反选/取消。绑定 MultiSelectModel。

- [ ] **Step 3: SongMenuSheet**

7 项菜单（播放/稍后播放/添加到.../分享歌曲/歌曲详情页/清理缓存/不喜欢）。装配：播放→playback.playSingle；稍后播放→playback.playNext；添加到...→弹列表选择（library.playlists+收藏）调 add/toggleLove；分享→ShareSheet/复制歌名；详情页→打开源网页 URL。清理缓存/不喜欢 S2 暂置灰或最小实现，记入 Backlog（S6/S7 补全）。多选中⋮→批量稍后播放/批量添加。

- [ ] **Step 4: OnlineListView**

组合：LazyVStack/List 行 + 分页（onEndReached 加载更多、footer 加载中/到底啦/失败重试）+ 多选底栏 + 菜单 sheet。输入 songs/加载闭包/播放回调。受设置开关控制列显示。

- [ ] **Step 5: 构建验证**

Run: `xcodegen generate && xcodebuild ... build`
Expected: BUILD SUCCEEDED

- [ ] **Step 6: Commit**

```bash
git add LxMusic/Features/Components
git commit -m "feat: replicate OnlineList component with badges, multi-select, menu, pagination"
```

---

### Task 3: 搜索页重建

**Files:**
- Modify: `LxMusic/Features/Search/SearchView.swift`（重建为 Android 布局）
- Modify: `LxMusic/Features/Search/SearchViewModel.swift`（音源/类型/联想/热搜/历史状态）
- Create: `LxMusic/Features/Search/SearchBlankView.swift`（热搜/历史胶囊）
- Create: `LxMusic/Features/Search/TipSearchOverlay.swift`

- [ ] **Step 1: 顶栏**

左音源选择器（文字按钮点击弹下拉 Menu：单曲 kw/kg/tx/wy/mg+all；源名受 common.sourceNameType alias/real）；右搜索输入框（clear 按钮）。类型 tab「歌曲/歌单」（激活 c-primary-font-active+下划线）。

- [ ] **Step 2: 联想浮层**

输入 debounce 500ms 调 tipSearch，覆盖结果区浮层行高36，点击词条提交搜索，失焦隐藏。

- [ ] **Step 3: 空态 SearchBlankView**

text 空时：两开关都关→居中大字22「搜我所想~~😉」；否则热搜（标题16+胶囊流式背景 c-button-background 点击即搜）+历史（标题16+橡皮擦清全部+胶囊长按单删）。受 search.isShowHotSearch/isShowHistorySearch。

- [ ] **Step 4: 结果区**

单曲→OnlineListView（聚合 all 时 showSource=true）；歌单→网格卡片（正方形封面圆角4+右上源标签+名字12号2行）点击进歌单详情。分页。

- [ ] **Step 5: 构建 + 模拟器截图验证**

Run: build + 安装启动截图。验收：音源下拉/类型 tab/联想/热搜历史胶囊/结果列表徽章/多选/菜单 可见可用。截图 /tmp/s2-search.png 等。

- [ ] **Step 6: 全量测试 + Commit**

Run: `xcodebuild test ...` 无回归。
```bash
git add LxMusic/Features/Search
git commit -m "feat: replicate Android search page with source selector, tips, hot/history"
```

---

### Task 4: 接入导航壳 + 收尾

**Files:**
- Modify: `LxMusic/Navigation/DrawerTabShell.swift`（搜索 Tab 用新 SearchView）

- [ ] **Step 1: 替换搜索 Tab 为新 SearchView**，装配 viewModel/service/playback/library。
- [ ] **Step 2: 构建 + 模拟器端到端截图**（搜索→结果→多选→菜单→播放）。
- [ ] **Step 3: 全量测试 + 打包 IPA**。
- [ ] **Step 4: Commit + 回顾**（追加 backlog Sprint 2 段）。

```bash
git add LxMusic/Navigation docs/superpowers/plans/2026-11-16-agile-backlog.md
git commit -m "feat: wire replicated search into navigation shell"
```

## Sprint 2 验收
- OnlineList 行布局/徽章/多选/菜单/分页对齐 Android；搜索页音源下拉/类型/联想/热搜历史/结果复刻。
- 全量测试通过，模拟器截图验证，IPA 打包。
- Backlog 记录：清理缓存/不喜欢菜单 S6/S7 补全；歌单详情 S3。
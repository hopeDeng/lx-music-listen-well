# Sprint 4 我的列表 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 复刻 Android 我的列表（列表导航抽屉/列表管理/歌曲菜单/多选/列表搜索）与 .lxmc gzip 数据互通（导入导出，兼容桌面端）。

**Architecture:** 新增 .lxmc 编解码器（gzip+JSON schema）与排序/去重纯逻辑（TDD）。重建 MineView 为抽屉导航+歌曲列表（复用 OnlineListView）+管理菜单+歌曲菜单+多选。扩展 UserLibraryStore 增 default 试听列表与排序/去重/移动/位置操作。换源 findMusic 实现核心匹配（完整版进 Backlog）。

**Tech Stack:** SwiftUI iOS16、XCTest、Compression/zlib（gzip）、UserLibraryStore、OnlineSourceService.search、OnlineListView。

**权威参考（Android，相对 lx-music-mobile/src/）：**
- 页面：`screens/Home/Views/Mylist/`（index:55 抽屉82%上限400；MyList/List:40 行高40 chevron+名+⋮；MusicList/ActiveList:61 当前列表名+搜索按钮；ListMusicSearch 200ms 防抖模糊匹配）
- 管理菜单：`MyList/ListMenu.tsx:89`（新建/重命名/排序/去重/关联本地文件夹/列表同步/导入/导出/删除；default/love 禁改名/同步/删除）
- 排序：`MyList/utils.ts:24`（name|singer|album|time|source × up|down|random；time 解析 mm:ss，null 排前）
- 去重：`utils.ts:106`（歌名小写去括号标点分组）
- 歌曲菜单：`MusicList/ListMenu.tsx:71`（播放/下一曲/收藏到/移动到/调整位置/换源/复制歌名/编辑元数据local/源详情/清缓存/不喜欢/删除）
- 换源：`MusicToggleModal`+`musicSdk/index.js:74 findMusic`（并发搜5源各25，歌手分割排序去标点小写，时长差≤5s，三级匹配+9级优先级）
- **.lxmc**：`utils/tools.ts:153 handleSaveFile`（JSON UTF-8→标准 gzip）；单列表 `{"type":"playListPart_v2","data":{id,name,source?,sourceListId?,locationUpdateTime,list:[MusicInfo]}}`；全部 `{"type":"playList_v2","data":[...]}`（首两项 default/love）；导入同 id 冲突→覆盖或 id+="__"+ts 新建。
- 模型：特殊 id default/love/temp；MusicInfo.meta 含 qualitys 数组+_qualitys 字典+源特定字段（kg hash/tx strMediaMid/mg copyrightId/local filePath+ext）。

**iOS 现有：** UserLibraryStore（loveID="loved"，playlists/recent/createPlaylist/add/remove/rename/delete/replaceSongs/merge）；UserPlaylist（id/name/isLoved/source/sourceListId/songs/createdAt）；MusicInfo（id/name/singer/source/interval/albumName/picUrl/meta:[String:JSONValue]）；OnlineListView。需增 default 列表、排序/去重/移动/位置操作、.lxmc 映射（love↔loved）。

**构建/测试：** destination 'platform=iOS Simulator,name=iPhone 16 Pro'，timeout 600000。每 Task 提交。

---

### Task 1: .lxmc 编解码器（TDD）

**Files:**
- Create: `LxMusic/Core/Library/LxmcCodec.swift`
- Test: `LxMusicTests/LxmcCodecTests.swift`

- [ ] **Step 1: 写失败测试**

```swift
import XCTest
@testable import LxMusic

final class LxmcCodecTests: XCTestCase {
  func testGzipRoundTrip() throws {
    let original = Data("hello 洛雪".utf8)
    let gz = try LxGzip.compress(original)
    XCTAssertEqual(gz.prefix(2), Data([0x1f, 0x8b]))   // gzip magic
    XCTAssertEqual(try LxGzip.decompress(gz), original)
  }
  func testEncodeDecodePart() throws {
    let list = LxmcList(id: "userlist_1", name: "我的列表", source: nil, sourceListId: nil, locationUpdateTime: nil,
      list: [MusicInfo(id: "kw1", name: "歌", singer: "歌手", source: "kw", interval: "03:55", albumName: "专辑", picUrl: nil, meta: ["songId": .string("1")])])
    let data = try LxmcCodec.encodePart(list)
    let back = try LxmcCodec.decode(data)
    guard case .part(let p) = back else { return XCTFail("not part") }
    XCTAssertEqual(p.name, "我的列表")
    XCTAssertEqual(p.list.first?.name, "歌")
    XCTAssertEqual(p.list.first?.meta["songId"]?.stringValue, "1")
  }
  func testEncodeAll() throws {
    let a = LxmcList(id: "default", name: "试听列表", source: nil, sourceListId: nil, locationUpdateTime: nil, list: [])
    let data = try LxmcCodec.encodeAll([a])
    let back = try LxmcCodec.decode(data)
    guard case .all(let lists) = back else { return XCTFail("not all") }
    XCTAssertEqual(lists.first?.id, "default")
  }
  func testPlainJSONImport() throws {
    let json = #"{"type":"playListPart_v2","data":{"id":"x","name":"n","list":[]}}"#
    let back = try LxmcCodec.decode(Data(json.utf8))
    guard case .part(let p) = back else { return XCTFail() }
    XCTAssertEqual(p.id, "x")
  }
}
```

- [ ] **Step 2: 运行验证失败** `-only-testing:LxMusicTests/LxmcCodecTests` Expected FAIL。

- [ ] **Step 3: 实现**

`LxGzip`：标准 gzip 容器（10字节头 1f 8b 08 00... + raw deflate + CRC32 + ISIZE little-endian）。用 Compression `compression_encode_buffer(COMPRESSION_ZLIB)` 得 raw deflate，自行拼 gzip 头尾；解压跳头、用 COMPRESSION_ZLIB 解 deflate、校验可选。CRC32 自实现查表。
`LxmcList`：id/name/source/sourceListId/locationUpdateTime/list:[MusicInfo]（Codable，meta 保留 JSONValue）。
`LxmcCodec`：encodePart→{"type":"playListPart_v2","data":list} gzip；encodeAll→{"type":"playList_v2","data":[...]} gzip；decode：.json 明文否则 gunzip，解析后若仍字符串再 parse 一次；按 type 判别 .part/.all（兼容 playListPart 旧格式可暂只认 v2）。
提供 MusicInfo↔Android schema 映射（meta 直传 JSONValue 保留 qualitys/_qualitys/源字段）。

- [ ] **Step 4: 运行验证通过** Expected PASS（4 用例）。
- [ ] **Step 5: Commit** `feat: add .lxmc gzip codec compatible with desktop format`

---

### Task 2: 列表排序/去重逻辑（TDD）

**Files:**
- Create: `LxMusic/Core/Library/ListOrganize.swift`
- Test: `LxMusicTests/ListOrganizeTests.swift`

- [ ] **Step 1: 写失败测试**

```swift
import XCTest
@testable import LxMusic

final class ListOrganizeTests: XCTestCase {
  private func song(_ name: String, _ singer: String, _ interval: String?) -> MusicInfo {
    MusicInfo(id: name, name: name, singer: singer, source: "kw", interval: interval, albumName: nil, picUrl: nil, meta: [:])
  }
  func testSortByNameUp() {
    let s = [song("b","x","01:00"), song("a","y","02:00")]
    XCTAssertEqual(ListOrganize.sort(s, field: .name, direction: .up).map(\.name), ["a","b"])
  }
  func testSortByTimeUp() {
    let s = [song("b","x","02:00"), song("a","y","01:00")]
    XCTAssertEqual(ListOrganize.sort(s, field: .time, direction: .up).map(\.name), ["a","b"])
  }
  func testSortTimeNullFirst() {
    let s = [song("b","x","01:00"), song("a","y",nil)]
    XCTAssertEqual(ListOrganize.sort(s, field: .time, direction: .up).first?.name, "a")
  }
  func testDedupeGroups() {
    let s = [song("晴天","周杰伦","04:00"), song("晴天 (Live)","周杰伦","04:10"), song("稻香","周杰伦","03:00")]
    let groups = ListOrganize.duplicateGroups(s)
    XCTAssertEqual(groups.count, 1)
    XCTAssertEqual(groups.first?.count, 2)
  }
}
```

- [ ] **Step 2: 运行验证失败** Expected FAIL。
- [ ] **Step 3: 实现** ListOrganize.sort(field: name/singer/album/time/source, direction: up/down/random)；time 解析 mm:ss→秒 null 排前(up)；文本 localeCompare。duplicateGroups：歌名小写去括号内容+标点分组，返回 count>1 的组。
- [ ] **Step 4: 运行验证通过** Expected PASS（4 用例）。
- [ ] **Step 5: Commit** `feat: add list sort and dedupe logic`

---

### Task 3: 我的列表 UI 重建

**Files:**
- Modify: `LxMusic/Features/Library/MineView.swift`（重建为抽屉导航+歌曲列表）
- Create: `LxMusic/Features/Library/MyListDrawer.swift`、`ListManageMenu.swift`、`ListMusicSearchOverlay.swift`
- Modify: `LxMusic/Core/Library/UserLibraryStore.swift`（增 default 列表/排序/去重/移动/位置操作）

- [ ] **Step 1: Store 扩展** 增 default 试听列表（id="default"，不可改名/删除）；sortList(id:field:direction:)、dedupe(id:keep:)、move(song:from:to:)、updatePosition(id:song:to:)、reorderLists。loveID 映射 Android "love"（导出时）。
- [ ] **Step 2: 抽屉导航 MyListDrawer** 宽82%上限400，行高40 chevron+列表名+⋮（开管理菜单）；列表序：default/love/用户自建/当前播放队列（temp→playback.queue）；点击切 activeList 关抽屉；持久化上次选中。
- [ ] **Step 3: 歌曲区** 顶栏当前列表名（点击开抽屉）+搜索按钮；复用 OnlineListView 显示 activeList 歌曲（多选/菜单）；列表内搜索 ListMusicSearchOverlay（200ms 防抖，name/singer/album 包含+模糊，点击定位）。
- [ ] **Step 4: 管理菜单 ListManageMenu** 新建/重命名/排序（字段+方式弹窗）/去重（重复组弹窗）/导入/导出/删除（default/love 禁改名/删除）；排序/去重调 Store；导入导出调 LxmcCodec+文件选择器（UIDocumentPicker）/分享。
- [ ] **Step 5: 构建+测试** build+test 无回归。
- [ ] **Step 6: Commit** `feat: replicate my-list drawer navigation, management menu, search`

---

### Task 4: 歌曲菜单动作 + 换源

**Files:**
- Create: `LxMusic/Features/Library/MyListSongMenu.swift`、`MusicToggleSourceSheet.swift`、`MusicPositionSheet.swift`
- Modify: 歌曲菜单装配

- [ ] **Step 1: 歌曲菜单** 播放/下一曲播放/收藏到/移动到/调整位置/换源/复制歌名/删除（local 编辑元数据、源详情、清缓存、不喜欢 按可行性装配或置灰记 Backlog）。移动/收藏弹列表选择（addMusicLocationType top/bottom）；调整位置输入1基序号。
- [ ] **Step 2: 换源 MusicToggleSourceSheet** 并发搜 kw/kg/tx/wy/mg 各25（OnlineSourceService.search），Tab 按源切换，候选试听；核心匹配（歌名+歌手包含+时长差≤5s）排序；确认→删旧加新移回原位（完整 findMusic 9级优先级/versionChars 记 Backlog）。
- [ ] **Step 3: 多选批量** 批量播放/收藏/移动/删除（数量确认）。
- [ ] **Step 4: 构建+测试+截图** build+test；模拟器截图列表抽屉/管理菜单/歌曲菜单/换源。
- [ ] **Step 5: Commit** `feat: add my-list song menu actions and source toggle`

---

### Task 5: 接入壳 + 收尾

**Files:**
- Modify: `LxMusic/Navigation/DrawerTabShell.swift`（我的列表 Tab→新 MineView）

- [ ] **Step 1: 装配** 我的列表 Tab→MineView。
- [ ] **Step 2: 端到端截图** 列表导航/管理菜单/排序/去重/导入导出/换源/多选。.lxmc 导出→重新导入 round-trip 验证。
- [ ] **Step 3: 全量测试 + IPA**。
- [ ] **Step 4: Commit + backlog 回顾**（Sprint 4 段；Backlog：findMusic 完整9级/versionChars、关联本地文件夹 SAF、列表同步 syncSourceList、listUpdateInfo、不喜欢 S7、编辑元数据 local）。

## Sprint 4 验收
- 我的列表抽屉导航/管理菜单/歌曲菜单/多选/搜索对齐 Android；.lxmc 导入导出与桌面格式互通（round-trip 测试）。
- 全量测试通过，截图验证，IPA。
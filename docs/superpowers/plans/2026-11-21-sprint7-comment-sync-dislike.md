# Sprint 7 评论+同步+不喜欢+协议/更新弹窗+清理 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 复刻 Android 剩余子系统到 iOS：评论页、lx-sync 客户端（替换 WebDAV）、不喜欢规则、Pact/Version 弹窗，并清理自建遗留死代码。

**Architecture:** 纯逻辑 TDD（DislikeRules/DislikeSkip/SyncCrypto/SyncFrame）+ 协议注入（SyncTransport）；评论数据复用已含 comment API 的 music-sdk.js 桥（OnlineSourceService.comments）；UI 沿用 LxTheme/i18n/纯 SwiftUI 头部模式（iOS18 sheet 教训）。

**Tech Stack:** SwiftUI iOS16、CommonCrypto（AES-128-ECB PKCS7）、CryptoKit（MD5）、Security（RSA-2048 OAEP-SHA1）、URLSessionWebSocketTask、XcodeGen、XCTest。

**通用命令：**
- 生成工程：`xcodegen generate`
- 单测：`xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' test`
- 构建安装：`xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build/sim build && xcrun simctl install booted build/sim/Build/Products/Debug-iphonesimulator/LxMusic.app && xcrun simctl launch booted com.hopedeng.lxmusic`
- 截图：`xcrun simctl io booted screenshot /tmp/s7-<name>.png`；点击/拖拽用 `osascript -l JavaScript /tmp/simclick.js click <wx> <wy>` / `drag ...`（坐标映射 wx=732+px*402/1179, wy=159.4+py*871.6/2556）。

**Android 参照根：** `../lx-music-mobile/src/`（下称 M/）。

---

## File Structure

| 文件 | 职责 |
|---|---|
| Create `LxMusic/Core/Dislike/DislikeRules.swift` | 规则解析/匹配/规范化纯逻辑 |
| Create `LxMusic/Core/Dislike/DislikeSkip.swift` | 切歌跳过 disliked 纯逻辑 |
| Create `LxMusic/Core/Dislike/DislikeStore.swift` | settings 持久化 ObservableObject |
| Create `LxMusicTests/DislikeRulesTests.swift` | T1 测试 |
| Modify `LxMusic/Core/Playback/PlaybackController.swift` | init 增 dislike 闭包参；playNext 用 DislikeSkip |
| Modify `LxMusic/Features/Components/SongMenuSheet.swift` | 启用在线 dislike(:82)+我的列表 dislike+menuHeight |
| Create `LxMusic/Features/Settings/DislikeEditSheet.swift` | 规则编辑弹窗 |
| Modify `LxMusic/Features/Settings/OtherSettingsGroups.swift` | dislikeList 行启用(:404-414)；Sync 组换 lx-sync(T6)；Version 组换模态(T7) |
| Modify `LxMusic/Core/OnlineSources/OnlineSourceService.swift` | comments limit 默认 15 |
| Create `LxMusicTests/CommentModelTests.swift` | T2 模型 fixture 测试 |
| Create `LxMusic/Features/Player/CommentView.swift` | 评论页（hot/new pager+楼层+分页） |
| Modify `LxMusic/Features/Player/NowPlayingView.swift` | :326 评论按钮启用→sheet CommentView |
| Modify `LxMusic/Features/Song/SongDetailView.swift` | CommentSheet→CommentView |
| Create `LxMusic/Core/Sync/SyncCrypto.swift` | md5/AES-ECB/RSA-OAEP |
| Create `LxMusic/Core/Sync/SyncProtocol.swift` | 常量/parseUrl/helloVerdict/backoff/SyncFrame |
| Create `LxMusicTests/SyncCryptoTests.swift` | T4 测试（node fixture） |
| Create `LxMusic/Core/Sync/SyncClient.swift` | 握手+WS+message2call+重连+模块 |
| Create `LxMusic/Core/Sync/SyncTransport.swift` | HTTP/WS 协议注入 |
| Create `Tools/sync-mock/server.mjs` | node mock 同步服务端（E2E） |
| Create `LxMusic/Features/Settings/SyncModeModal.swift` | merge/overwrite 模式选择 |
| Delete `LxMusic/Features/Settings/SyncSettingsSection.swift`、`LxMusic/Core/Sync/SyncService.swift`、`LxMusic/Core/Sync/WebDAVClient.swift` | T6 WebDAV 移除 |
| Create `LxMusic/Features/Components/PactModal.swift` | 首启许可协议 |
| Create `LxMusic/Features/Components/VersionModal.swift` | 更新窗口 |
| Create `LxMusic/Core/Version/VersionChecker.swift` | version.json 8 源回退 |
| Modify `LxMusic/App/{AppContainer,LxMusicApp,RootView}.swift` | 装配 DislikeStore/SyncClient；Pact 首启呈现 |
| Delete 死代码（T8 清单） | HomeView/HomeViewModel/UserPlaylistDetailView/RecentSongsView/AccountBindingView/MiniPlayerView/LyricDetailView/LxSongBadge/CommentSheet/BoardDetailView |

---

### Task 1: 不喜欢规则（TDD+集成）

**Files:** Create `LxMusic/Core/Dislike/DislikeRules.swift`、`DislikeSkip.swift`、`DislikeStore.swift`、`LxMusicTests/DislikeRulesTests.swift`；Modify PlaybackController/SongMenuSheet/OtherSettingsGroups/AppContainer；Create DislikeEditSheet。

**语义（M/utils/dislikeManage.ts:16-47 + M/store/dislikeList/action.ts:6-13）：** 行 split `\n`；每行 split `@`（maxSplits 1）得 name/singer；各部分 `@`→`#`、lowercase、trim；name+singer→names("name@singer")；仅 name→musicNames；仅 singer→singerNames("@singer")；canonical=去重保序 join `\n`。匹配：歌曲 name/singer 同样 escape 后三集合精确命中。

- [ ] **Step 1: 写失败测试** `LxMusicTests/DislikeRulesTests.swift`

```swift
import XCTest
@testable import LxMusic

final class DislikeRulesTests: XCTestCase {
  func testParseThreeTiers() {
    let r = DislikeRules(rules: "晴天@周杰伦\n七里香\n@林俊杰")
    XCTAssertTrue(r.names.contains("晴天@周杰伦"))
    XCTAssertTrue(r.musicNames.contains("七里香"))
    XCTAssertTrue(r.singerNames.contains("林俊杰"))
  }
  func testCanonicalDedupeKeepsOrder() {
    let r = DislikeRules(rules: "b\na\nb\n@a\n")
    XCTAssertEqual(r.canonical, "b\na\n@a")
  }
  func testEscapeAtAndLowerTrim() {
    let r = DislikeRules(rules: "A@B@C\n  D  ")
    XCTAssertTrue(r.names.contains("a@b#c"))
    XCTAssertTrue(r.musicNames.contains("d"))
  }
  func testHasDislikeTiers() {
    let r = DislikeRules(rules: "晴天@周杰伦\n七里香\n@林俊杰")
    XCTAssertTrue(r.hasDislike(name: "晴天", singer: "周杰伦"))
    XCTAssertTrue(r.hasDislike(name: "七里香", singer: " anyone "))
    XCTAssertTrue(r.hasDislike(name: "任意", singer: "林俊杰"))
    XCTAssertFalse(r.hasDislike(name: "晴天", singer: "林俊杰"))
  }
  func testHasDislikeEscapesSongSide() {
    let r = DislikeRules(rules: "a#b")
    XCTAssertTrue(r.hasDislike(name: "A@B", singer: ""))
  }
  func testAddAppendsCanonical() {
    let r = DislikeRules(rules: "x").adding(name: "Y", singer: "Z")
    XCTAssertEqual(r.canonical, "x\ny@z")
    XCTAssertTrue(r.hasDislike(name: "y", singer: "z"))
  }
  func testEmptyRules() {
    let r = DislikeRules(rules: "")
    XCTAssertEqual(r.canonical, "")
    XCTAssertFalse(r.hasDislike(name: "a", singer: "b"))
  }
  func testSkipSequential() {
    let disliked: Set<Int> = [1, 2]
    let next = DislikeSkip.nextIndex(mode: .listLoop, count: 4, current: 0, played: [], manual: true, randomPick: { $0.lowerBound }, isDisliked: { disliked.contains($0) })
    XCTAssertEqual(next, 3)
  }
  func testSkipAllDislikedNil() {
    let next = DislikeSkip.nextIndex(mode: .listLoop, count: 3, current: 0, played: [], manual: true, randomPick: { $0.lowerBound }, isDisliked: { _ in true })
    XCTAssertNil(next)
  }
  func testSkipRandomUsesPick() {
    let next = DislikeSkip.nextIndex(mode: .random, count: 4, current: 0, played: [], manual: false, randomPick: { $0.lowerBound }, isDisliked: { $0 == 1 || $0 == 2 })
    XCTAssertEqual(next, 3)
  }
  func testSingleLoopAutoReplaysWhenNotDisliked() {
    let next = DislikeSkip.nextIndex(mode: .singleLoop, count: 4, current: 2, played: [], manual: false, randomPick: { $0.lowerBound }, isDisliked: { _ in false })
    XCTAssertEqual(next, 2)
  }
  func testListAutoEndStops() {
    let next = DislikeSkip.nextIndex(mode: .list, count: 4, current: 3, played: [], manual: false, randomPick: { $0.lowerBound }, isDisliked: { _ in false })
    XCTAssertNil(next)
  }
  func testNoDislikeMatchesPolicy() {
    let next = DislikeSkip.nextIndex(mode: .listLoop, count: 4, current: 3, played: [], manual: false, randomPick: { $0.lowerBound }, isDisliked: { _ in false })
    XCTAssertEqual(next, 0)
  }
}
```

- [ ] **Step 2: 运行确认失败**（DislikeRules/DislikeSkip 未定义）。
- [ ] **Step 3: 实现** `DislikeRules.swift`

```swift
import Foundation

struct DislikeRules: Equatable {
  private(set) var names: Set<String> = []
  private(set) var musicNames: Set<String> = []
  private(set) var singerNames: Set<String> = []
  private(set) var canonical: String = ""

  private static func norm(_ s: String) -> String {
    s.replacingOccurrences(of: "@", with: "#")
      .lowercased()
      .trimmingCharacters(in: .whitespaces)
  }

  init(rules: String) {
    var list: [String] = []
    for item in rules.split(separator: "\n", omittingEmptySubsequences: false) {
      if item.isEmpty { continue }
      let parts = item.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
      let name = Self.norm(String(parts[0]))
      let singer = parts.count > 1 ? Self.norm(String(parts[1])) : ""
      if !name.isEmpty {
        if !singer.isEmpty {
          let rule = "\(name)@\(singer)"
          names.insert(rule); list.append(rule)
        } else {
          musicNames.insert(name); list.append(name)
        }
      } else if !singer.isEmpty {
        singerNames.insert(singer); list.append("@\(singer)")
      }
    }
    var seen = Set<String>()
    canonical = list.filter { seen.insert($0).inserted }.joined(separator: "\n")
  }

  func hasDislike(name: String, singer: String) -> Bool {
    let n = Self.norm(name), s = Self.norm(singer)
    return musicNames.contains(n) || singerNames.contains(s) || names.contains("\(n)@\(s)")
  }

  func adding(name: String, singer: String) -> DislikeRules {
    DislikeRules(rules: canonical + "\n" + name + "@" + singer)
  }
}
```

`DislikeSkip.swift`

```swift
import Foundation

enum DislikeSkip {
  /// 顺序模式以 cur 前移扫描跳过 disliked；random 以 skipped 并入 played 重选；
  /// singleLoop 自动重播当前曲（若当前曲 disliked 则停）。
  static func nextIndex(
    mode: PlayMode, count: Int, current: Int?, played: [Int], manual: Bool,
    randomPick: (Range<Int>) -> Int, isDisliked: (Int) -> Bool
  ) -> Int? {
    guard count > 0 else { return nil }
    var cur = current
    var skipped: [Int] = []
    for _ in 0..<count {
      guard let next = PlayNextPolicy.nextIndex(
        mode: mode, count: count, current: cur,
        played: played + skipped, manual: manual, randomPick: randomPick
      ) else { return nil }
      if !isDisliked(next) { return next }
      if mode == .singleLoop && !manual { return nil }
      skipped.append(next)
      cur = next
    }
    return nil
  }
}
```

`DislikeStore.swift`

```swift
import Foundation
import Combine

@MainActor
final class DislikeStore: ObservableObject {
  @Published private(set) var rules: DislikeRules
  private let settings: LxSettings
  static let key = "dislike.list"

  init(settings: LxSettings) {
    self.settings = settings
    self.rules = DislikeRules(rules: settings.string(Self.key))
  }

  func hasDislike(_ song: MusicInfo) -> Bool {
    rules.hasDislike(name: song.name, singer: song.singer)
  }

  func add(name: String, singer: String) {
    rules = rules.adding(name: name, singer: singer)
    settings.set(Self.key, rules.canonical)
  }

  func overwrite(_ text: String) {
    rules = DislikeRules(rules: text)
    settings.set(Self.key, rules.canonical)
  }
}
```

（LxSettings defaults 增 `"dislike.list": ""`。）

- [ ] **Step 4: 运行测试确认通过**（13 用例）。
- [ ] **Step 5: 控制器接入** PlaybackController init 增参 `dislike: ((MusicInfo) -> Bool)? = nil` 存属性；playNext(manual:) 内 :228 改：

```swift
guard let next = DislikeSkip.nextIndex(
  mode: playMode, count: queue.count, current: currentIndex,
  played: playedList, manual: manual,
  randomPick: { Int.random(in: $0) },
  isDisliked: { [queue, dislike] idx in dislike?(queue[idx]) ?? false }
) else { player.pause(); return }
```

AppContainer lazy playback 装配传 `dislike: { [dislike] in dislike.hasDislike($0) }`（dislike 为新增 lazy var DislikeStore(settings: settings)）。
- [ ] **Step 6: 歌曲菜单** SongMenuSheet :82 `menuItem(title: i18n.t("dislike"), disabled: true) {}` 启用：disabled 条件 `dislikeStore.hasDislike(song)`；action 弹确认 alert（有 singer 用 `lists_dislike_music_singer_tip` 否则 `lists_dislike_music_tip`，{name}/{singer} 参数）→确认后 `dislikeStore.add`、toast `lists_dislike_music_add_tip`、若 `playback.current?.id == song.id` 则 `playback.playNext(manual: true)`。myListMenu(:138-197) 在 delete 后加同项；menuHeight(:199-208) 计数 +1。SongMenuSheet 增 `@EnvironmentObject var dislike: DislikeStore`（LxMusicApp 注入）。
- [ ] **Step 7: 设置编辑弹窗** OtherSettingsGroups :404-414 dislikeList 行启用：label `setting__other_dislike_list_label` {num}=rules.canonical 非空行数；按钮 `setting_other_dislike_list_show_btn` → DislikeEditSheet：TextEditor 绑定草稿串、placeholder `setting_dislike_list_input_tip`、tips `setting_dislike_list_tips`、保存→overwrite+toast `setting__other_dislike_list_saved_tip`、取消关闭。纯 SwiftUI 头部模式（关闭/标题/保存）。
- [ ] **Step 8: 全量测试+commit** `git add -A LxMusic LxMusicTests && git commit -m "feat: dislike rules with player skip and menu actions"`。

---

### Task 2: 评论数据层（limit 15+模型锁定）

**Files:** Modify OnlineSourceService.swift:184；Create LxMusicTests/CommentModelTests.swift。

- [ ] **Step 1: 失败测试**

```swift
import XCTest
@testable import LxMusic

final class CommentModelTests: XCTestCase {
  func testRawMapping() throws {
    let raw: [String: JSONValue] = [
      "id": .string("c1"), "text": .string("好听"), "userName": .string("u"),
      "avatar": .string("https://a/b.jpg"), "timeStr": .string("昨天"),
      "location": .string("广东"), "likedCount": .int(7), "replyNum": .int(2),
      "reply": .array([.object([
        "id": .string("r1"), "text": .string("回复"), "userName": .string("u2"),
        "timeStr": .string("今天"), "likedCount": .int(1),
      ])]),
    ]
    let c = try XCTUnwrap(OnlineComment(raw: raw))
    XCTAssertEqual(c.likedCount, 7)
    XCTAssertEqual(c.location, "广东")
    XCTAssertEqual(c.replies.count, 1)
    XCTAssertEqual(c.replyCount, 2)
  }
  func testEmptyTextNil() {
    XCTAssertNil(OnlineComment(raw: ["text": .string("  ")]))
  }
  func testReplyCountAtLeastReplies() throws {
    let raw: [String: JSONValue] = ["text": .string("t"), "replyNum": .int(0),
      "reply": .array([.object(["text": .string("r")])])]
    let c = try XCTUnwrap(OnlineComment(raw: raw))
    XCTAssertEqual(c.replyCount, 1)
  }
}
```

（JSONValue 枚举 case 名以现有 Models/JSONValue.swift 为准，若为 `.number` 则调整。）
- [ ] **Step 2: 运行**（应直接通过=锁定现有行为；若失败修模型）。
- [ ] **Step 3: limit 15** OnlineSourceService.comments `limit: Int = 20`→`15`（对照 M/screens/Comment/CommentHot.tsx:5）。
- [ ] **Step 4: SDK comment 冒烟** `node Tools/music-sdk/smoke.mjs`（若未含 comment：用 node 直接 require bundle 不可行（JSC 桥）→改在模拟器 E2E 验证，T3 截图真实 kw 评论）。确认 bundle 含 `getComment/getHotComment`（已验证存在）。
- [ ] **Step 5: 全量测试+commit** `feat: comment data layer limit 15 and model lock`。

---

### Task 3: 评论页 UI

**Files:** Create `LxMusic/Features/Player/CommentView.swift`；Modify NowPlayingView:326、SongDetailView:52-56。

**规格（M/screens/Comment/*）：**
- 呈现：NowPlayingView moreButton(icon:"bubble.right") 启用 → `.sheet { CommentView(song: playback.current, service: container.onlineService) }`（fullScreenCover 外无 NavigationView，用 sheet+纯头部）。SongDetailView 同替换 CommentSheet。
- 头部：返回 chevron + `comment_title` {name}（「{name}」的评论）。
- 本地源（song.source == "local"）→居中 `comment_not_support`（缺键则三语补）。
- Tab 栏高 34：`comment_tab_hot`/`comment_tab_new` + `({total})`；右刷新图标：同曲→toast `comment_refresh`，否则重载当前播放曲。
- TabView(.page) 双页懒加载；每页状态机 loading/refreshing/end/error/idle；limit 15；page 从 1；失败重试≤2（错误含"取消请求"不重试）；按 id 去重追加；page>=maxPage→end；onEndReached 加载更多；下拉刷新重置 page 1。
- 楼层 CommentFloor：avatar 36pt 圆角 4（AsyncImage 失败回退默认头像 SF person.crop.circle.fill）、userName 14、timeStr+`来自{location}` 12 灰、右 thumbs-up+likedCount 仅展示；正文超 3 行折叠 `comment_show_text`/`comment_hide_text`；images 可选 `comment_show_image`；replies 缩进 20+虚线分隔。
- 脚注：`list_loading`/`list_end`/`list_error`（点击重试）。
- 主题/i18n 全走 themeManager/i18n（禁止硬编码中文/静态 LxTheme）。

- [ ] **Step 1:** 实现 CommentView（含分页 ViewModel `CommentPageModel: ObservableObject`，service 注入协议 `CommentProviding` 便于预览/测试）。
- [ ] **Step 2:** 接线 NowPlayingView/SongDetailView。
- [ ] **Step 3:** xcodegen+构建安装；模拟器播放 kw 歌曲→PlayDetail→评论按钮→截图 /tmp/s7-c1-hot.png（热门楼层+计数）、s7-c2-new.png（最新）、s7-c3-expand.png（展开/回复）。逐张 Read 验证。
- [ ] **Step 4:** 全量测试+commit `feat: comment page with hot/new pager and floors`。

---

### Task 4: 同步加密+协议纯逻辑（TDD，node fixture 已验证）

**Files:** Create SyncCrypto.swift/SyncProtocol.swift/LxMusicTests/SyncCryptoTests.swift。

**语义（M/plugins/sync/utils.ts + client/auth.ts + client/utils.ts:72-117）：**
- AES：plaintext=base64(text) 的 UTF8 字节；AES-128-ECB **PKCS7**（Java 'AES' 默认=PKCS5，desktop node 默认 PKCS7，互通一致）；输出 base64。解密逆：base64→解密→UTF8(base64 串)→base64 解码→text。
- key=base64( md5hex(authCode).prefix(16) 的 ASCII )。
- RSA：2048，OAEP-SHA1；auth 消息公钥 PEM 去换行去头尾。
- helloMsg `Hello~::^-^::~v4~`；idPrefix `OjppZDo6`；authMsg `lx-music auth::`；msgConnect `lx-music connect`。
- frame：>1024 字符→`cg_`+gzipBase64（LxmcCodec.compress）；收 `cg_` 前缀→decompress。
- parseUrl：去尾 `/`；https→wss；hostPath=去协议前缀。
- backoff：`min(2000 + (failedNum/2)*3000, 30000)`。

**Fixture（node 已验证）：**
- authCode "123456" → key `ZTEwYWRjMzk0OWJhNTlhYg==`
- aesEncrypt("lx-music auth::\nTESTPUBLICKEY\niPhone\nlx_music_mobile", key) = `+axrvFwfOAYmiRqHyG+ocLtG80daWupZXwsAFXkdh3ME4J97YmBmY3zMTcFh7dharKRziYQulDdalxVWjM/qrQ+/VxD4Cpr6HkRWLm5zC60=`
- aesEncrypt("Hello~::^-^::~v4~", key) = `JDVwX/HD4niG7NGuHXQyTsWyxRmBIRaWxoOZvlFc/+o=`
- RSA 固定密钥对（SPKI/PKCS8 PEM，单行）：
  PUB=`-----BEGIN PUBLIC KEY-----MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAp8ugWrFwNDCO09XSf26H6QOZC0kE1WLbmIxkpXF0B70nYzcYeY47IGPFtyMnQ2/oBvr/qHlnTS7TVF9rXPTR2YqFt3h+DveRjab6t2IOVft1yA/DVRzoh194DQHhnGYv2KJ4Cxj6C6aJwPg+OXQPZBUlfZRZvwyDDRDp2Q/UCyYOO27vHsRo/1pc47+ujmCIKvu7X1a1CmM2mgVNXESYX34+yWoHZDjs3UktvKk7BJHBCmOB2Tkp8z7QgdkjNH1cVGm5z1qN1euF8phyn5djI3kWLhEanONg/zwbousBGyqoqIOU6X6iJi2PYO7+9l4VpqdFt9L7DRaFZUcm8UZJiwIDAQAB-----END PUBLIC KEY-----`
  PRIV=`-----BEGIN PRIVATE KEY-----MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQCny6BasXA0MI7T1dJ/bofpA5kLSQTVYtuYjGSlcXQHvSdjNxh5jjsgY8W3IydDb+gG+v+oeWdNLtNUX2tc9NHZioW3eH4O95GNpvq3Yg5V+3XID8NVHOiHX3gNAeGcZi/YongLGPoLponA+D45dA9kFSV9lFm/DIMNEOnZD9QLJg47bu8exGj/Wlzjv66OYIgq+7tfVrUKYzaaBU1cRJhffj7JagdkOOzdSS28qTsEkcEKY4HZOSnzPtCB2SM0fVxUabnPWo3V64XymHKfl2MjeRYuERqc42D/PBui6wEbKqiog5TpfqImLY9g7v72XhWmp0W30vsNFoVlRybxRkmLAgMBAAECggEAG919ikIoS4p61aQPOnldGa2ux0h/hH5P0IQUHMN8DOL1PQ1Dw8ACgqz/AxxT42ecpTgep9hNduxdTQgxmLTReqp97UuVx5+GbPs7bKPclJvXYft4KVTNKtoIYkSbNnFj5bqJa/JgZ/nmq4SuNLVY7vpyCOpPgyItS0ixRQpTYOxSKX3pHEkYHVbZJb26HKJc++iLwM+m/bbYvpA2WUamHKjUPLZ6nLbaAlUQB0q+PiesX/1+GHQIalJzVMYqAP70IFgq6/qPQCiJj6d6TbdxjmHvKsLyrmb/OG5eELPCUBwE2NU4HVTiQEMXcgz9OesYMXBiweNLe0YdTA4PR+plUQKBgQDootKt6NHKGdQ7+DOK1cG5euS6bvy2tyzaNe/pzPFQDxAQRB/ZRUxB6MzVV1pEnDG3HiWbcfDewrcdhvsEWaE/5/NooXKGdezcvZy8FyudXNvluJvQQKMlz7aPqRI6RR2R4TSsy7Y9wZiklXxUipRJfI7BBG67D8MJu58w/f+98QKBgQC4pbja2c7Pn6c2XrOZ09744TDlvT2kfItGlpwHrw5sxw1tUrBvCVsV+Z+hn2ao8+Kbmf0wfJ0a1QJ9x68qFTTtOFe1fBrsuDfrc6UAL93//xoZ04HvT5GFEca20cIH3Yj3wbhhQK1vJpTyk7zq640n1AoMPStpmRvpOTaZ3+azOwKBgCtn1e9k9V/EGflmghdxcsfsyiiO9NAStWexkKYK+yt45AJk85xSdbwGd9GGju0mR5BnK5UpWUv3ALudp9BT+OY3nQ70sK2t6xf0uP3PRPADl3PxUgE1TjuL2gBMB36fzridUHq9N6+mI5jx21Ta1ngvqWMSNKbqdfWm8Djv63vBAoGAEoh/v2exPGG39NsYh84eSTjBIa4W69WcXR9s1dCaUAzCqkBseRilTdVaUmyfb0HbcubH5P/8/N54e4t5Z23tfAn1s7+bLDtpUXawDw6+550BT6pNFmoUHxkjquHu6b8wqj2Fdi15uvhSZu6xPZsa9e5we74AB39Yr9YQRu2USFUCgYEAgMSCcpnQ4/StEWnAC72xrnrjaKHk9umooeG62saqTHs9En3utR9/AhZXT89K34BowqhWButUknPlv3SLj1kORl31dJa/hPsGbosWGbdN04ut1FDelC0zqKmvIo9lZwzCSQVEkXGNXfD/OcVNCQBWdj0DKUNUlnVwxvEEjmbeVrc=-----END PRIVATE KEY-----`
  node OAEP-SHA1 加密 "Hello~::^-^::~v4~" = `iZ/NOZpemgsd4vEEAGPuvQH77pPLTDb4P703zp2S53VtxAncbzYOHthFNVj4/X3CEZTq9b+yMVmmxsiPeoIak4nRtwqRT8/V35hEicScqKyW3/l0VF1SXucmWEbEDIePIS9vm23lLSII0aKDQ36qvmrF857IplyXLus4EJ7SnxTY0G6hzhMazHhAPvNCFdJPJMpGMu9SXj5pC0iYcRkMd7UclMzsyLlr/vHOc11E6tDuDS64DbQVStxTPn2Mq6qiZ56P7Rlamezj0Ll7DrF7lXA3rWEDqeMbxadN7R5v8bSVh7EWcwLdrOf6B04rscp9P177E4NfXYuJToL43B55ww==`

- [ ] **Step 1: 失败测试** SyncCryptoTests：md5Hex("123456")=="e10adc3949ba59abbe56e057f20f883e"；deriveKey==fixture key；aesEncrypt==fixture enc；aesDecrypt(enc)==原文；aesDecrypt(helloEnc)==helloMsg；rsaDecrypt(ENC, PRIV)==helloMsg；rsaEncrypt→rsaDecrypt 自往返；generateKeyPair 公钥 PEM 含 BEGIN/END；SyncFrame encode 短串不变/长串 cg_ 往返；parseUrl("https://h:9527/")→(wss:,https:,h:9527)；helloVerdict 相等 ok/版本高抛 highServiceVersion/低抛 low/垃圾 false；backoff(0)=2000、(4)=8000、(20)=30000。
- [ ] **Step 2: 运行确认失败。**
- [ ] **Step 3: 实现** SyncCrypto（CommonCrypto CCCrypt kCCOptionECBMode|kCCOptionPKCS7Padding；Security SecKeyCreateRandomKey 2048 + SecKeyCopyExternalRepresentation；PEM 包装：公钥 SPKI 头 `-----BEGIN PUBLIC KEY-----`、私钥 PKCS8 头；若 SecKey 公钥导出为 PKCS1 需转 SPKI——用 node fixture 交叉测试锁定：Swift 导入 PUB PEM 加密→node 用 PRIV 解密验证，E2E mock 覆盖）；SyncProtocol 常量+纯函数。
- [ ] **Step 4: 运行确认通过。**
- [ ] **Step 5: commit** `feat: sync crypto and protocol helpers with node-verified fixtures`。

---

### Task 5: SyncClient（握手+WS+RPC+重连+模块）

**Files:** Create SyncTransport.swift/SyncClient.swift/Tools/sync-mock/server.mjs；Create LxMusicTests/SyncClientTests.swift。

**协议（M/plugins/sync/client/client.ts:30-148 + modules/*）：**
1. GET /hello 校验；GET /id 去前缀得 serverId。
2. 有 authCode→codeAuth：key=deriveKey；生成 RSA；msg=aesEncrypt("lx-music auth::\n{pubBody}\n{deviceName}\nlx_music_mobile", key)（iOS deviceName 用 UIDevice.current.name，platform 段固定 `lx_music_mobile` 保持互通）；GET /ah header m；响应 base64 RSA-OAEP 解密→KeyInfo{clientId,key,serverName} 按 serverId 持久化（UserDefaults JSON `sync.authKeys`）。
3. 无 authCode→取 stored KeyInfo，缺→throw missingAuthCode；keyAuth：GET /ah headers i=clientId, m=aesEncrypt("lx-music auth::"+deviceName, key)；响应 aesDecrypt==helloMsg。
4. WS `{ws}://{hostPath}/socket?i={clientId}&t={aesEncrypt("lx-music connect", key)}`。
5. message2call：call `{name:"<path joined '.'>__<rand>", path:[...], data:[args]}`；response `{name,error,data}`；超时 120s；收 call 按 path 路由 handler 并回 `{name,error:null,data}`。
6. 帧 encryptMsg/decryptMsg（cg_ gzip）。
7. server 字面 `ping`→重置 31s 计时（超時 close 重连）；close 1000/4100 不重连；backoff 重试。
8. 模块：连接后 server 调 `getEnabledFeatures`→回 `{list:1,dislike:1}`（features 版本均 1）；`finished`→status connected+toast；list handler：list_sync_get_md5=md5Hex(JSON.stringify(listData))、list_sync_get_sync_mode→弹 SyncModeModal 返回模式串、list_sync_get_list_data→listData、list_sync_set_list_data→overwrite、list_sync_finished→注册本地变更推送；dislike 同构（rules 串）。
9. listData 形状 `{defaultList:[MusicInfo], loveList:[MusicInfo], userList:[{id,name,source?,list:[MusicInfo]}]}`（M/plugins/sync/listEvent.ts:17-29）；从 UserLibraryStore 映射；set 走 library 覆盖（love↔loved 兼容 LxmcImporter 映射）。
10. 本地变更推送：library 变更→`onListSyncAction {action:'list_data_overwrite',data}`；dislike 变更→dislike 同。
11. status `{status:Bool,message:String}` @Published 供设置页。

- [ ] **Step 1: 失败测试** SyncClientTests（注入 FakeTransport）：codeAuth 消息构造==fixture enc（deviceName 固定 "iPhone"）；keyAuth header 构造；RPC call/response 关联（fake 回响应→await 返回值）；cg_ 长帧往返；ping 超时纯逻辑 `PingWatchdog.isExpired(last:now:)`；backoff 序列；模块 getEnabledFeatures 回 {list:1,dislike:1}；list md5 与 node 对照（fixture listData JSON 的 md5 由 node 生成嵌入）。
- [ ] **Step 2: 运行确认失败。**
- [ ] **Step 3: 实现** SyncTransport 协议（httpGet(url,headers)→(text,code)；wsConnect(url)→WSConnection send/receive/close）+ URLSession 实现；SyncClient 按上述 1-11。
- [ ] **Step 4: 运行确认通过。**
- [ ] **Step 5: mock server** Tools/sync-mock/server.mjs（node http+ws，若 ws 未安装用 `npm i ws --prefix Tools/sync-mock`）：/hello 回 helloMsg；/id 回 idPrefix+"mock1"；/ah codeAuth：aesDecrypt(m,key) 取 pubBody→SPKI PEM→RSA-OAEP 加密 KeyInfo{clientId:"c1",key:deriveKey("123456"),serverName:"Mock"}；keyAuth 校验；/socket：升级后发 `getEnabledFeatures` call、收响应后发 `finished`，随后发 `list_sync_get_md5`、`list_sync_get_sync_mode`（客户端模态选 overwrite 后继续）、`list_sync_get_list_data`、`list_sync_set_list_data`(mock 数据)、`list_sync_finished`；帧 cg_ 处理；周期 ping。
- [ ] **Step 6: E2E** 启动 mock（`node Tools/sync-mock/server.mjs`，端口 9527）；模拟器设置 Sync 填 http://127.0.0.1:9527 + authCode 123456 启用→截图 s7-s1-connected.png（status 已连接）+列表被 mock 覆盖验证。
- [ ] **Step 7: 全量测试+commit** `feat: lx-sync client with handshake, rpc and list/dislike modules`。

---

### Task 6: 同步设置 UI+WebDAV 移除

**Files:** Modify OtherSettingsGroups SyncSettingsGroup(:494-684)；Create SyncModeModal.swift；Delete SyncSettingsSection.swift/SyncService.swift/WebDAVClient.swift；Modify AppContainer（删 sync lazy var）。

- [ ] **Step 1:** SyncSettingsGroup 保留 enable/host/authCode/history 行；status 行改绑 syncClient.status（`sync_status_disabled` 当未启用）；删 Backlog notice(:524)+WebDAV embed(:529)；enable 切换→client.start/stop；auth 失败 missingAuthCode/Auth failed→ConfirmAlert 输 authCode（对照 M/screens/Home/Views/Setting/settings/Sync/IsEnable.tsx）。
- [ ] **Step 2:** SyncModeModal：标题 serverName+模块；选项 `sync__list_mode_*`/`sync__dislike_mode_*`（merge/overwrite 双向+_full/cancel，键见 zh-cn.json:371-445）；返回选择串给 RPC。
- [ ] **Step 3:** 删三文件+AppContainer.sync；全工程 grep `SyncService|WebDAV` 清零。
- [ ] **Step 4:** xcodegen+全量测试+构建安装；截图 s7-s2-settings.png（Sync 组无 WebDAV）。
- [ ] **Step 5: commit** `feat: lx-sync settings UI, retire webdav sync`。

---

### Task 7: PactModal+VersionModal

**Files:** Create PactModal.swift/VersionModal.swift/VersionChecker.swift；Modify RootView（首启呈现）、OtherSettingsGroups VersionSettingsGroup(:448-487)+About pact 入口(:707)。

**Pact（M/navigation/components/PactModal.tsx，硬编码中文，不引 i18n）：** 标题"许可协议"；正文逐字（含链接 Apache-2.0→http://www.apache.org/licenses/LICENSE-2.0 、GitHub→https://github.com/lyswhut/lx-music-mobile#readme ）：

```
在使用本软件前，你（使用者）需签署本协议才可继续使用！
本项目基于 Apache License 2.0 许可证发行，以下协议是对于 Apache License 2.0 的补充，如有冲突，以以下协议为准。
词语约定：本协议中的“本项目”指 LX Music（洛雪音乐）移动版项目；“使用者”指签署本协议的使用者；“官方音乐平台”指对本项目内置的包括酷我、酷狗、咪咕等音乐源的官方平台统称；“版权数据”指包括但不限于图像、音频、名字等在内的他人拥有所属版权的数据。
一、数据来源
1.1 本项目的数据来源原理是从各官方音乐平台的公开服务器中拉取数据（与未登录状态在官方平台 APP 获取的数据相同），经过对数据简单地筛选与合并后进行展示，因此本项目不对数据的准确性负责。
1.2 本项目本身没有获取某个音频数据的能力，本项目使用的在线音频数据来源来自软件设置内“自定义源”设置所选择的“源”返回的在线链接。例如播放某首歌，本项目所做的只是将希望播放的歌曲名、艺术家等信息传递给“源”，若“源”返回了一个链接，则本项目将认为这就是该歌曲的音频数据而进行使用，至于这是不是正确的音频数据本项目无法校验其准确性，所以使用本项目的过程中可能会出现希望播放的音频与实际播放的音频不对应或者无法播放的问题。
1.3 本项目的非官方平台数据（例如“我的列表”内列表）来自使用者本地系统或者使用者连接的同步服务，本项目不对这些数据的合法性、准确性负责。
二、版权数据
2.1 使用本项目的过程中可能会产生版权数据。对于这些版权数据，本项目不拥有它们的所有权。为了避免侵权，使用者务必在 24 小时内 清除使用本项目的过程中所产生的版权数据。
三、音乐平台别名
3.1 本项目内的官方音乐平台别名为本项目内对官方音乐平台的一个称呼，不包含恶意。如果官方音乐平台觉得不妥，可联系本项目更改或移除。
四、资源使用
4.1 本项目内使用的部分包括但不限于字体、图片等资源来源于互联网。如果出现侵权可联系本项目移除。
五、免责声明
5.1 由于使用本项目产生的包括由于本协议或由于使用或无法使用本项目而引起的任何性质的任何直接、间接、特殊、偶然或结果性损害（包括但不限于因商誉损失、停工、计算机故障或故障引起的损害赔偿，或任何及所有其他商业损害或损失）由使用者负责。
六、使用限制
6.1 本项目完全免费，且开源发布于 GitHub 面向全世界人用作对技术的学习交流，本项目不对项目内的技术可能存在违反当地法律法规的行为作保证。
6.2 禁止在违反当地法律法规的情况下使用本项目，对于使用者在明知或不知当地法律法规不允许的情况下使用本项目所造成的任何违法违规行为由使用者承担，本项目不承担由此造成的任何直接、间接、特殊、偶然或结果性责任。
七、版权保护
7.1 音乐平台不易，请尊重版权，支持正版。
八、非商业性质
8.1 本项目仅用于对技术可行性的探索及研究，不接受任何商业（包括但不限于广告等）合作及捐赠。
九、接受协议
9.1 若你使用了本项目，将代表你接受本协议。
* 若协议更新，恕不另行通知，可到开源地址查看。
```

tip："若你（使用者）接受以上协议，请点击下面的“接受”按钮签署本协议；若不接受，请点击“不接受”后退出软件并清除本软件的所有数据。"
按钮：不接受→exit(0)；接受 20s 倒计时禁用 `接受（N）`→0 后启用；已同意→单"关闭"。首次接受：settings common.isAgreePact=true→dismiss→2s 后 alert 正文"本软件完全免费且开源，如果你是花钱购买的，请直接给差评！\n\nThis software is free and open source." 按钮"好的 (OK)"→checkUpdate()。
RootView：onAppear 若 !settings.bool("common.isAgreePact") 呈现 PactModal（fullScreenCover 不可滑掉）。

**Version（M/utils/version.js:16-23 + core/version.ts）：** VersionChecker 顺序尝试 8 URL（timeout 10s，每 URL 重试≤3）：
1 https://raw.githubusercontent.com/lyswhut/lx-music-mobile/master/publish/version.json
2 https://registry.npmjs.org/lx-music-mobile-version-info/latest
3 https://cdn.jsdelivr.net/gh/lyswhut/lx-music-mobile/publish/version.json
4 https://fastly.jsdelivr.net/gh/lyswhut/lx-music-mobile/publish/version.json
5 https://gcore.jsdelivr.net/gh/lyswhut/lx-music-mobile/publish/version.json
6 https://registry.npmmirror.com/lx-music-mobile-version-info/latest
7 https://gitee.com/lyswhut/lx-music-mobile-versions/raw/master/version.json
8 http://cdn.stsky.cn/lx-music/mobile/version.json
（npm 源取 .version/.desc？对照 core/version.ts 解析；direct 取 {version,desc,history}）。
VersionModal 状态 checking/idle/error；isLatest（==当前版本 1.0.0）/new/unknown；按钮 i18n version_btn_*（close/ignore/ignore_cancel/update/retry）；ignore 存 `ignore_version`；unknown toast 7 天一次 `ignore_version_fail_tip_time`。iOS 无 APK 安装：update 按钮→openUrl 发布页（对照桌面行为降级，Backlog 记）。
VersionSettingsGroup：删假"已是最新版本"alert，按钮 `setting_version_show_ver_modal` 打开 VersionModal；About pact 入口(:707)启用→PactModal（已同意态"关闭"）。

- [ ] **Step 1:** 实现三文件+接线。
- [ ] **Step 2:** 构建安装；`xcrun simctl spawn booted defaults write com.hopedeng.lxmusic ...` 不可靠（LxSettings 自有存储）→用卸载重装触发首启：`xcrun simctl uninstall booted com.hopedeng.lxmusic && install && launch`→截图 s7-p1-pact.png（倒计时禁用）、等 20s s7-p2-accept.png、接受后 s7-p3-freealert.png。
- [ ] **Step 3:** 设置 Version 组打开更新窗口截图 s7-v1-modal.png（网络真实检查）。
- [ ] **Step 4:** 全量测试+commit `feat: pact and version modals`。

---

### Task 8: 清理+收尾

**Files:** Delete 死代码清单；Modify pbxproj via xcodegen；backlog；IPA；commit。

- [ ] **Step 1: 删除**（先 grep 确认零引用再删）：`Features/Home/HomeView.swift`、`Features/Home/HomeViewModel.swift`、`Features/Library/UserPlaylistDetailView.swift`、`Features/Library/RecentSongsView.swift`、`Features/Account/AccountBindingView.swift`、`Features/Player/MiniPlayerView.swift`、`Features/Player/LyricDetailView.swift`、`Features/Components/LxSongBadge.swift`、`Features/Player/CommentSheet.swift`、`Features/Leaderboard/BoardDetailView.swift`。AccountStore：若仅 HomeView/AccountBindingView 消费→连 `Core/Account/*` 删+AppContainer/LxMusicApp 注入移除；否则保留。
- [ ] **Step 2:** xcodegen+全量测试（期望 366+新增 全绿）。
- [ ] **Step 3:** 模拟器回归截图：s7-f1-home.png（壳正常）、s7-f2-mylist.png、s7-f3-playdetail.png（评论按钮可用）。
- [ ] **Step 4:** Release IPA：`xcodebuild -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/release CODE_SIGNING_ALLOWED=NO build`→Payload zip→报 size+sha256。
- [ ] **Step 5:** backlog 追加 Sprint 7 节（T1-T8 要点/测试数/截图/提交/回顾/Backlog：桌面歌词、fontSize 全局、横屏、罗马音、tempPlayList、蓝牙键、缓冲字、version 安装降级、md5 互通键序、Log 系统、toast 设施）。
- [ ] **Step 6:** commit `feat: sprint 7 wrap-up, retire legacy self-built features`。
- [ ] **Step 7:** 全部完成后主代理 kill caffeinate PID 85052（恢复 macOS 睡眠）+清理遗留 http.server（PID 21893/33578）与 /tmp/ua-server。

---

## Self-Review 清单（写完后主代理执行）

1. Spec 覆盖：评论/同步/不喜欢/Pact/Version/清理 六项均有任务。
2. 占位符扫描：无 TBD；UI 任务给规格+Android 路径+键名（子代理可执行）。
3. 类型一致：DislikeRules/DislikeSkip/SyncCrypto/SyncFrame 命名跨任务一致；OnlineCommentPage.total 已存在；LxmcCodec.compress/decompress 复用。
# Sprint 5 播放详情 + 播放核心 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 复刻 Android PlayDetail（封面/歌词双页滑动、控制条、设置弹窗、定时退出）与播放核心（5 播放模式、playedList、音质降级链、倍速/音量、错误自动切歌、进度保存）。

**Architecture:** 纯逻辑（模式切歌策略/音质解析）TDD 先行；PlaybackController 集成策略与 playedList；PlayerEngine 增 rate/volume；NowPlayingView 重建为 Android Vertical 布局；LyricView 重建逐行歌词页。

**Tech Stack:** SwiftUI iOS16、XCTest、AVPlayer、LxSettings、LxThemeManager、LxI18n。

**权威参考（Android，相对 lx-music-mobile/src/）：**
- 页面：`screens/PlayDetail/Vertical/index.tsx:73-94`（Header+PagerView 左右滑 2 页：0 封面 Pic / 1 歌词 Lyric+底部 Player）；歌词页 keepAwake。
- 顶栏 `Vertical/components/Header.tsx:45-55`：返回 chevron-left｜歌名+歌手｜定时按钮 TimeoutExitBtn→TimeoutExitEditModal｜设置 slider→SettingPopup。**无收藏/更多菜单**。
- 底部 `Vertical/Player/index.tsx:14-18`：PlayInfo(进度)→ControlBtn(仅 上一曲/播放暂停/下一曲 三大按钮, ControlBtn.tsx:59-64)→MoreBtn(4 按钮: DesktopLyricBtn/MusicAddBtn→MusicAddModal/PlayModeBtn/CommentBtn, MoreBtn/index.tsx:10-15)。
- 进度 `PlayInfo.tsx:31-41`：ProgressBar 拖动 seek + 当前时间/Status 状态字/总时长。
- 歌词 `Vertical/Lyric.tsx`：逐行 FlatList，激活行高亮(:72-83)；字号 lrcFontSize/10(:67-70)；对齐 playDetail.style.align；自动滚动 viewPosition 0.42(:155,168)；手动拖动暂停 3s(:198-208)；翻译/罗马音 0.8 倍字号(:100-106)；PlayLine 歌词进度条（isShowLyricProgressSetting 开启时, :329）。
- 设置弹窗 `PlayDetail/components/SettingPopup/index.tsx:42-50` 五项：LyricProgress 开关/Volume 0-100/PlaybackRate 60-200 step1 含重置 1x(SettingPlaybackRate.tsx:18-19)/LrcFontSize 100-300 step2/LrcAlign left|center|right(SettingLrcAlign.tsx:13-17)。
- 定时 `components/TimeoutExitEditModal.tsx`：分钟自由输入 + checkbox「播完当前曲再退出」(player.timeoutExitPlayed 默认 true)→startTimeoutExit(min*60)。
- 模式 `config/constant.ts:115-129`：MUSIC_TOGGLE_MODE_LIST = [listLoop, random, list, singleLoop, none]，PlayModeBtn 按序循环。
- 切歌 `core/player/player.ts`：playNext(:411-505) 自动 ended：listLoop 末回 0；random 过滤已播随机；list 末尾 -1 停止；singleLoop 不变；none 停止。**手动切歌 list/singleLoop/none 视作 listLoop**(:474-481)。playPrev(:510-592) playedList 向前找，否则 random 随机/listLoop|list 首回尾。playedList=随机已播历史去重 push(store/player/action.ts:67-72)，**不持久化**。
- 音质 `core/music/utils.ts:216-230`：TRY_QUALITYS_LIST=['flac24bit','flac','320k']；getPlayQuality 从所选档 slice 向下找歌曲+源支持档，否则 '128k'。音质单选 UI 在设置页 Player/PlayHighQuality.tsx:29（128k/320k/flac/flac24bit）。
- 引擎事件 `core/init/player/playerEvent.ts:89-114`：URL 失败刷新 2 次仍败→前台错误 5s 后 next；`core/init/player/player.ts:20-31` ended→playNext(true)；timeoutExit `core/player/timeoutExit.ts:15-22`：到时若 timeoutExitPlayed&&isPlay→播完当前曲退出，否则直接退出。
- 进度保存 `core/init/player/playProgress.ts:13-20`：2s 节流 savePlayInfo{time,maxTime,listId,index}，键 player.isSavePlayTime（默认 false）。
- 默认设置 `config/defaultSetting.ts:18-43`：player.togglePlayMethod='listLoop'、player.playQuality='128k'、player.volume=1、player.playbackRate=1、player.isSavePlayTime=false、player.timeoutExitPlayed=true、playDetail.style.align='left'、playDetail.vertical.style.lrcFontSize=210、playDetail.isShowLyricProgressSetting=false、player.isShowLyricTranslation=false、player.isShowLyricRoma=false。
- PlayerBar `components/player/PlayerBar/index.tsx:21-35`：Pic+Title 点击进详情；PlayInfo 顶部细进度线（common.allowProgressBarSeek 决定可拖）；ControlBtn 播放暂停+下一曲。

**iOS 现有：**
- `LxMusic/Core/Playback/PlaybackController.swift`：PlayMode 仅 sequence/single/shuffle（需换 5 模式）；queue/currentIndex/play(queue:startingAt:)/playSingle/playNext()/playNext(_:)/playPrevious/replaceSong/removeFromQueue；lyricOffset ±5s 持久化；onSongPlayed 回调；loadAndPlayCurrent 失败仅 errorMessage 无自动切歌。
- `LxMusic/Core/Player/PlayerEngine.swift`：AVPlayer；state/current/errorMessage；onNext/onPrevious；**无 rate/volume**。
- `LxMusic/Core/SourceEngine/ScriptSourceManager.swift`：qualityKey="playback.quality" 默认 "auto"；quality(for:) selectQuality qualityOrder=["320k","flac","flac24bit","128k"]（语义与 Android 不同，需换 QualityResolver）。
- `LxMusic/Core/Playback/SleepTimer.swift`：start(minutes:)/cancel()/tick()，remaining/endDate；**无 timeoutExitPlayed**。
- `LxMusic/Features/Player/`：NowPlayingView(450行 旧版详情)/LyricView(76行)/MiniPlayerView/PlayerQueueSheet/SleepTimerSheet/CommentSheet/LyricDetailView。
- `LxMusic/Navigation/LxPlayerBar.swift`：壳底部迷你条（已有 seek）。
- LxSettings 全量键已含 player.*/playDetail.*（S1 移植 53 键，核对含 playbackRate/volume/lrcFontSize/align/isShowLyricProgressSetting/isShowLyricTranslation/isShowLyricRoma/timeoutExitPlayed/isSavePlayTime/togglePlayMethod/playQuality）。

**构建/测试：** `cd /Users/hope_deng/works/mine/lx-music/lx-music-ios && xcodegen generate && xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build|test`，timeout 600000。每 Task 提交。

---

### Task 1: 5 播放模式 + 切歌策略 + playedList（TDD）

**Files:**
- Create: `LxMusic/Core/Playback/PlayMode.swift`（从 PlaybackController.swift 移出并替换枚举）、`LxMusic/Core/Playback/PlayNextPolicy.swift`
- Modify: `LxMusic/Core/Playback/PlaybackController.swift`（playMode 类型换、playNext/playPrevious 走策略、playedList 记录）
- Test: `LxMusicTests/PlayNextPolicyTests.swift`

- [ ] **Step 1: 写失败测试**

```swift
import XCTest
@testable import LxMusic

final class PlayNextPolicyTests: XCTestCase {
  private func next(_ mode: PlayMode, count: Int, current: Int?, played: [Int] = [], manual: Bool = false) -> Int? {
    PlayNextPolicy.nextIndex(mode: mode, count: count, current: current, played: played, manual: manual, randomPick: { $0.lowerBound })
  }
  func testModeCycleOrder() {
    XCTAssertEqual(PlayMode.allCases.map(\.rawValue), ["listLoop", "random", "list", "singleLoop", "none"])
    XCTAssertEqual(PlayMode.listLoop.next, .random)
    XCTAssertEqual(PlayMode.none.next, .listLoop)
  }
  func testListLoopWraps() {
    XCTAssertEqual(next(.listLoop, count: 3, current: 2), 0)
  }
  func testListAutoStopsAtEnd() {
    XCTAssertNil(next(.list, count: 3, current: 2))
    XCTAssertEqual(next(.list, count: 3, current: 1), 2)
  }
  func testListManualWrapsAtEnd() {
    XCTAssertEqual(next(.list, count: 3, current: 2, manual: true), 0)
  }
  func testSingleLoopAutoReplays() {
    XCTAssertEqual(next(.singleLoop, count: 3, current: 1), 1)
  }
  func testSingleLoopManualAdvances() {
    XCTAssertEqual(next(.singleLoop, count: 3, current: 1, manual: true), 2)
  }
  func testNoneAutoStops() {
    XCTAssertNil(next(.none, count: 3, current: 1))
  }
  func testNoneManualWraps() {
    XCTAssertEqual(next(.none, count: 3, current: 2, manual: true), 0)
  }
  func testRandomExcludesPlayed() {
    // randomPick 取范围下界；played=[0,1] 时候选应剩 2
    XCTAssertEqual(next(.random, count: 3, current: 0, played: [0, 1]), 2)
  }
  func testRandomAllPlayedFallsBack() {
    XCTAssertEqual(next(.random, count: 2, current: 0, played: [0, 1]), 0)
  }
  func testRandomManualExcludesCurrent() {
    XCTAssertEqual(next(.random, count: 3, current: 1, manual: true), 0)
  }
  func testPrevUsesPlayedHistory() {
    XCTAssertEqual(PlayNextPolicy.prevIndex(mode: .random, count: 4, current: 2, played: [0, 3, 2], randomPick: { $0.lowerBound }), 3)
  }
  func testPrevListLoopWrapsToTail() {
    XCTAssertEqual(PlayNextPolicy.prevIndex(mode: .listLoop, count: 3, current: 0, played: [], randomPick: { $0.lowerBound }), 2)
  }
  func testPrevListAutoStopsAtHead() {
    XCTAssertNil(PlayNextPolicy.prevIndex(mode: .list, count: 3, current: 0, played: [], randomPick: { $0.lowerBound }))
  }
}
```

- [ ] **Step 2: 运行验证失败** `-only-testing:LxMusicTests/PlayNextPolicyTests` Expected FAIL（编译缺类型）。
- [ ] **Step 3: 实现**

`PlayMode.swift`：
```swift
enum PlayMode: String, CaseIterable {
  case listLoop, random, list, singleLoop, none
  var symbol: String {
    switch self {
    case .listLoop: return "repeat"
    case .random: return "shuffle"
    case .list: return "arrow.right"
    case .singleLoop: return "repeat.1"
    case .none: return "arrow.right.to.line"
    }
  }
  var next: PlayMode {
    let all = Self.allCases
    return all[(all.firstIndex(of: self)! + 1) % all.count]
  }
}
```
`PlayNextPolicy.swift`：
```swift
enum PlayNextPolicy {
  static func nextIndex(mode: PlayMode, count: Int, current: Int?, played: [Int], manual: Bool, randomPick: (Range<Int>) -> Int) -> Int? {
    guard count > 0 else { return nil }
    let cur = current ?? -1
    if mode == .random {
      let excluded = manual ? Set([cur]) : Set(played)
      let candidates = (0..<count).filter { !excluded.contains($0) }
      if candidates.isEmpty { return manual ? (cur + 1) % count : randomPick(0..<count) }
      return candidates[randomPick(0..<candidates.count)]
    }
    let effective: PlayMode = (manual && (mode == .list || mode == .singleLoop || mode == .none)) ? .listLoop : mode
    switch effective {
    case .singleLoop: return current
    case .none: return nil
    case .list:
      guard cur + 1 < count else { return nil }
      return cur + 1
    default: return (cur + 1) % count
    }
  }
  static func prevIndex(mode: PlayMode, count: Int, current: Int?, played: [Int], randomPick: (Range<Int>) -> Int) -> Int? {
    guard count > 0 else { return nil }
    let cur = current ?? 0
    if let pos = played.lastIndex(of: cur), pos > 0 { return played[pos - 1] }
    if mode == .random {
      let candidates = (0..<count).filter { $0 != cur }
      return candidates.isEmpty ? cur : candidates[randomPick(0..<candidates.count)]
    }
    if mode == .list { return cur > 0 ? cur - 1 : nil }
    return (cur - 1 + count) % count
  }
}
```
PlaybackController：删旧 PlayMode 枚举；`@Published var playMode: PlayMode`（init 读 LxSettings/defaults "player.togglePlayMethod"，didSet 写回）；`private(set) var playedList: [Int] = []`（loadAndPlayCurrent 时去重 append currentIndex）；playNext()→`playNext(manual: true)`；新增 `func playNext(manual: Bool)` 调策略（randomPick: { Int.random(in: $0) }），nil→player.pause()+currentIndex 保持；ended 回调 onNext 改 manual:false；playPrevious 调 prevIndex；play(queue:startingAt:) 清空 playedList。所有旧 `.sequence/.single/.shuffle` 引用点（LxPlayerBar/NowPlayingView/PlayerQueueSheet/测试）同步改 `.listLoop/.singleLoop/.random`。

- [ ] **Step 4: 运行验证通过** Expected PASS（14 用例）+ 全量无回归。
- [ ] **Step 5: Commit** `feat: five play modes with played-list next/prev policy`

---

### Task 2: 音质降级链 + 倍速/音量（TDD）

**Files:**
- Create: `LxMusic/Core/Playback/QualityResolver.swift`
- Modify: `LxMusic/Core/Player/PlayerEngine.swift`（rate/volume）、`LxMusic/Core/SourceEngine/ScriptSourceManager.swift`（quality(for:) 走 QualityResolver，设置键改 player.playQuality）、`LxMusic/Core/Playback/PlaybackController.swift`（@Published playbackRate/volume 绑定设置+引擎）
- Test: `LxMusicTests/QualityResolverTests.swift`

- [ ] **Step 1: 写失败测试**

```swift
import XCTest
@testable import LxMusic

final class QualityResolverTests: XCTestCase {
  func testDefault128k() {
    XCTAssertEqual(QualityResolver.resolve(selected: "128k", song: ["flac", "320k", "128k"], source: ["flac", "320k", "128k"]), "128k")
  }
  func testSelectedFlacSupported() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac", song: ["flac", "320k", "128k"], source: ["flac", "320k", "128k"]), "flac")
  }
  func testDowngradeWhenSongLacksFlac() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac", song: ["320k", "128k"], source: ["flac", "320k", "128k"]), "320k")
  }
  func testDowngradeWhenSourceLacks() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac24bit", song: ["flac24bit", "flac", "320k", "128k"], source: ["320k", "128k"]), "320k")
  }
  func testFallback128kWhenNothingUsable() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac", song: ["96k"], source: ["96k"]), "128k")
  }
  func testNilSongSupportsTriesSourceOnly() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac24bit", song: nil, source: ["flac", "128k"]), "flac")
  }
  func testSelected320kSkipsFlac() {
    XCTAssertEqual(QualityResolver.resolve(selected: "320k", song: ["flac", "320k", "128k"], source: ["flac", "320k", "128k"]), "320k")
  }
}
```

- [ ] **Step 2: 运行验证失败** Expected FAIL。
- [ ] **Step 3: 实现**

```swift
enum QualityResolver {
  static let tryList = ["flac24bit", "flac", "320k"]
  static func resolve(selected: String, song: [String]?, source: [String]?) -> String {
    guard selected != "128k" else { return "128k" }
    let start = tryList.firstIndex(of: selected) ?? 0
    let chain = Array(tryList[start...]) + ["128k"]
    for quality in chain {
      if let song, !song.contains(quality) { continue }
      if let source, !source.contains(quality) { continue }
      return quality
    }
    return "128k"
  }
}
```
ScriptSourceManager：quality(for song:) 用 `QualityResolver.resolve(selected: 设置 player.playQuality（旧 playback.quality 迁移读取一次）, song: meta._qualitys 键数组（兼容 _types 映射 flac24bit/flac/320k/128k）, source: loaded.info.sources[source].qualitys)`；删旧 qualityOrder/selectQuality 或保留供 auto？统一走 resolver，"auto" 视作 flac24bit 起。
PlayerEngine：`var rate: Float = 1 { didSet { if state.isPlaying { player.rate = rate } } }`、`var volume: Float = 1 { didSet { player.volume = volume } }`；play(_:url:) 后 `player.rate = rate`（AVPlayer play() 会重置 rate=1，故 play() 改 `player.rate = rate`）。
PlaybackController：`@Published var playbackRate: Double`（init 读 player.playbackRate 默认 1，didSet 钳制 0.6...2.0 写设置+engine.rate）；`@Published var volume: Double`（0...1，写 player.volume+engine.volume）。

- [ ] **Step 4: 运行验证通过** Expected PASS（7 用例）+ 全量。
- [ ] **Step 5: Commit** `feat: android quality fallback chain, playback rate and volume`

---

### Task 3: 控制器集成（错误切歌/定时退出/进度保存）

**Files:**
- Modify: `LxMusic/Core/Playback/PlaybackController.swift`、`LxMusic/Core/Playback/SleepTimer.swift`
- Test: `LxMusicTests/PlaybackControllerTests.swift`（追加）

- [ ] **Step 1: 失败测试**（注入 FakeAudioPlaying/FakeSource 已有则复用）：
  - URL 首次失败重试一次仍败→errorMessage 置位且 5s 后自动 next（测试用可注入 autoNextDelay: TimeInterval=0 立即触发，断言 currentIndex 前进）
  - timeoutExitPlayed=true 定时到→正在播时置 stopAfterCurrent；ended 回调→pause 且不 next、timer 取消
  - timeoutExitPlayed=false 定时到→立即 pause
  - isSavePlayTime=true 播放中 seek/进度→节流保存（注入 saveInterval=0）；新控制器 init 同 defaults→恢复 queue/index/time（paused）
- [ ] **Step 2: 验证 FAIL。**
- [ ] **Step 3: 实现**：loadAndPlayCurrent catch→retryCount<1 重试（重新 musicURL）；仍败 errorMessage + Task sleep(autoNextDelay) 后 playNext(manual:false)（前台语义；后台直接 next 记 Backlog）。SleepTimer 增 `var stopAfterCurrent = false`、`var onFire: (() -> Void)?`；控制器装配 onFire：若 stopAfterCurrent(设置 player.timeoutExitPlayed) && isPlaying→置标志，ended 时 pause+cancel 不 next；否则 pause。进度保存：PlayerEngine state 增 nowPlayTime/maxPlayTime（若已有则用），控制器 Timer 2s（可注入）写 defaults JSON {queueKeys:[source#id], index, time}；init 若 isSavePlayTime 且存档存在→恢复 queue（按 keys 从存档 songs 字典）paused 状态 seek(time)。存档含 songs 全量 MusicInfo 以便恢复。
- [ ] **Step 4: 验证 PASS + 全量。**
- [ ] **Step 5: Commit** `feat: error auto-next, timeout-exit played mode, play progress save/restore`

---

### Task 4: PlayDetail 重建（Vertical 布局）

**Files:**
- Modify: `LxMusic/Features/Player/NowPlayingView.swift`（重建）
- Create: `LxMusic/Features/Player/PlayerSettingPopup.swift`、`LxMusic/Features/Player/TimeoutExitSheet.swift`
- Modify: `LxMusic/Features/Player/SleepTimerSheet.swift`（若与 TimeoutExitSheet 重复则替换装配）

- [ ] **Step 1: 页面骨架**：Header（chevron.left dismiss｜ VStack 歌名 16 c-font + 歌手 12 c-font-label 居中｜定时 icon "timer"｜设置 icon "slider.horizontal.3"）；TabView(.page) 2 页：封面页（AsyncImage 圆角 8 大图居中 + 上下留白）、歌词页（Task 5 LyricView）；底部 Player 区：PlayInfo（Slider 拖动 seek + HStack 当前时间 12 / 状态字(加载中/缓冲/错误) / 总时长 12 c-font-label）→ControlBtn（上一曲 "backward.fill" 32 / 播放暂停 "play.fill"/"pause.fill" 56 圆形 c-primary 底 / 下一曲 "forward.fill" 32）→MoreBtn 4 等分（桌面歌词 "text.alignleft" 置灰 Backlog｜收藏到 "plus.music"→AddToPlaylistSheet｜模式 playMode.symbol 点击循环写设置｜评论 "bubble.right" 置灰 Backlog S7）。歌词页时 UIApplication.shared.isIdleTimerDisabled = true（离开恢复）。
- [ ] **Step 2: PlayerSettingPopup** sheet 五项对照 SettingPopup：歌词进度开关(playDetail.isShowLyricProgressSetting)｜音量 Slider 0-100 绑 controller.volume*100｜倍速 Slider 60-200 step1 显示 x.xx + 重置 1x 按钮｜歌词字号 Slider 100-300 step2（playDetail.vertical.style.lrcFontSize）｜对齐三选 left/center/right（playDetail.style.align）。全部写 LxSettings 即时生效。
- [ ] **Step 3: TimeoutExitSheet**：分钟 TextField(.numberPad) + Toggle「播完当前曲再退出」(player.timeoutExitPlayed 默认 true) + 开始/取消按钮；开始→SleepTimer.start(minutes:)；进行中显示剩余（复用 SleepTimerSheet 剩余 UI）。
- [ ] **Step 4: 构建+全量测试** 无回归。
- [ ] **Step 5: Commit** `feat: replicate play detail vertical layout with setting popup and timeout exit`

---

### Task 5: 歌词页 + PlayerBar 对齐 + 收尾

**Files:**
- Modify: `LxMusic/Features/Player/LyricView.swift`（重建）、`LxMusic/Navigation/LxPlayerBar.swift`（核对细进度线/seek 开关）、壳装配核对
- Test: 歌词激活行定位纯逻辑若抽函数则 TDD（LyricLineIndex：给定 lines 时间数组+当前时间+offset→激活下标，二分/线性）

- [ ] **Step 1: 歌词页**：ScrollViewReader 逐行；字号 settings lrcFontSize/10 pt；对齐 left/center/right；激活行 c-primary 其余 c-font-label；翻译/罗马音行（Lyric 模型若有 extendedLyrics/translation 字段则显示，0.8 倍字号，开关 player.isShowLyricTranslation/isShowLyricRoma）；自动滚动激活行到 42% 高度（ScrollViewReader scrollTo + GeometryReader 计算或 scrollTo anchor UnitPoint(x:0.5,y:0.42)）；手动 DragGesture 暂停自动滚动 3s（DispatchWorkItem）；isShowLyricProgressSetting 开启时行侧显示可拖进度条（拖→seek 该行时间）；点击行→seek。空歌词显示「暂无歌词」i18n。
- [ ] **Step 2: PlayerBar 核对**：顶部 2pt 细进度线（c-primary）；common.allowProgressBarSeek 设置决定可拖/只读；封面+歌名点击进 PlayDetail；播放暂停+下一曲按钮。不符则修。
- [ ] **Step 3: 装配核对**：壳 PlayerBar 点击→新 NowPlayingView；环境对象齐全。
- [ ] **Step 4: 构建+全量测试+模拟器截图**：播放一首歌（搜索→播放）→详情封面页/歌词页滑动/控制条/模式循环 5 态/设置弹窗五项/定时弹窗/倍速生效/音质设置（设置页若未建则 Backlog S6，详情内不露音质）/进度保存恢复。截图 /tmp/s5-*.png 逐张 Read 验证，缺陷即修。
- [ ] **Step 5: unsigned IPA**（Release generic/platform=iOS CODE_SIGNING_ALLOWED=NO → build/ipa/Payload zip → LxMusic-unsigned.ipa，报体积 sha256）。
- [ ] **Step 6: Backlog 回顾** 追加 Sprint 5 段：横屏 Horizontal、桌面歌词、评论入口(S7)、tempPlayList 独立插队队列（现 playNext 插入近似）、后台错误直接 next、URL 刷新 2 次完整重试、加载超时 25s/100s 兜底、playedList 自动清理(isAutoCleanPlayedList)、startupAutoPlay/startupPushPlayDetailScreen、蓝牙歌词/通知封面等 Android 特有键。
- [ ] **Step 7: Commit** `feat: lyric page replication, player bar alignment, sprint 5 wrap-up`

## Sprint 5 验收
- 5 模式循环+playedList 切歌语义对齐 Android；音质降级链/倍速/音量/定时退出/进度保存可用；PlayDetail 双页滑动+设置弹窗五项+定时弹窗截图验证；全量测试绿；IPA。
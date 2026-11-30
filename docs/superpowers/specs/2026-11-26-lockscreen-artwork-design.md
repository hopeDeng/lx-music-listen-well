# 锁屏播放封面设计

**日期：** 2026-11-26

**目标：**
- 播放中的歌曲如果在起播后通过在线解析补齐了封面，锁屏/控制中心也显示该封面。
- 不阻塞出声，不重置播放进度或速率，不把旧歌封面带到新歌。
- 无封面、解析失败或下载失败时不生成占位图，保持系统默认无 artwork 状态。

## 背景与现状

- `LxMusic/Core/Player/PlayerEngine.swift:84` 的 `play(_:url:)` 在真正起播时调用 `nowPlaying.update(title:artist:duration:artworkURL:)`，封面来自当时队列中的 `music.picUrl`。
- `LxMusic/Core/Player/NowPlayingController.swift:27` 的 `update` 会保存标题、歌手、时长和封面 URL，清空旧 artwork、取消旧下载任务，然后 `refresh(elapsed: 0)` 并异步加载封面。
- `NowPlayingController.swift:43` 的 `refresh(elapsed:)` 每次都会写 `MPNowPlayingInfoPropertyPlaybackRate: 1.0`；封面下载完成后又调用 `refresh(elapsed: 0)`（`NowPlayingController.swift:70`），可能把锁屏进度跳回 0。
- `PlaybackController.swift:329` 的 `hydratedCover(for:)` 会在起播后解析 kg/kw 歌曲封面；`hydrateCurrentCover(for:at:)` 更新 `queue[index]` 并调用 `player.restoreCurrent(hydrated)`，但不会更新 `MPNowPlayingInfoCenter`。
- `PlayerEngine.swift:99` 的 `restoreCurrent` 只做展示态恢复；现有测试 `PlaybackControllerTests.swift:919` 明确断言其中不能出现 `nowPlaying.update(`。
- 因此会出现播放页与播放条已有封面，但锁屏/控制中心仍无封面或保留旧封面的不一致。

## 已确认决策

- 范围选 A：仅播放中场景。起播已有封面直接显示；起播后解析出的封面补到锁屏。
- 不处理应用重启后“恢复当前歌曲展示态但未播放”的锁屏元数据同步。
- 不处理暂停、清空队列等所有 Now Playing 状态的统一同步。
- 无封面或在线解析失败时不显示 artwork，不新增本地占位图或渐变封面。
- 采用“专用局部刷新”方案，不复用全量 `nowPlaying.update(...)`，不把 hydration 放到起播之前。
- `restoreCurrent` 继续不触碰锁屏元数据。
- 保留用户手改的应用名与黑胶阴影，不做无关改动。
- 不执行 `git add` / `git commit`。

## 方案选择

### 采用：专用局部刷新

- 在 `NowPlayingController` 增加只更新 artwork URL 的接口。
- 在 `PlayerEngine` 增加薄封装，并通过 `AudioPlaying` 协议暴露给 `PlaybackController`。
- `PlaybackController` 在 hydration 成功后调用该接口。
- 优点是只改锁屏 artwork，不影响播放进度、速率、标题歌手，也不破坏现有 `restoreCurrent` 契约。

### 不采用：复用 `nowPlaying.update(...)`

- 会清空旧 artwork、取消下载任务，并调用 `refresh(elapsed: 0)` 和写入 rate 1.0。
- 播放中调用会让锁屏进度跳回 0，暂停态也可能失真。

### 不采用：先解析封面再起播

- 能保证起播就有封面，但解析慢会阻塞出声。
- 与现有“封面解析不阻塞播放”的设计和测试冲突。

## 架构与组件设计

### NowPlayingController

- 新增 `updateArtworkURL(_ url: String?)`：
  - 只更新封面 URL 相关状态。
  - 清空当前 `artwork`，取消旧 `artworkTask`，重新走 `loadArtworkIfNeeded()`。
  - 不修改标题、歌手、时长。
  - 不调用 `refresh(elapsed:)`。
- `loadArtworkIfNeeded()` 的下载完成回调不再调用 `refresh(elapsed: 0)`，改为只把新 artwork 合并进 `MPNowPlayingInfoCenter.default().nowPlayingInfo`。
- 合并逻辑：
  - 以当前 `nowPlayingInfo` 为基础字典；不存在则用空字典。
  - 只写入 `MPMediaItemPropertyArtwork`。
  - 保留 `MPNowPlayingInfoPropertyElapsedPlaybackTime`、`MPNowPlayingInfoPropertyPlaybackRate`、标题、歌手、时长等现有键。
- 仍遵守 `player.isShowNotificationImage` 开关：关闭时不下载、不写 artwork。

### PlayerEngine 与 AudioPlaying

- `PlayerEngine` 新增 `refreshNowPlayingArtwork(_ music: MusicInfo)`，内部只调用 `nowPlaying.updateArtworkURL(music.picUrl)`。
- `AudioPlaying` 协议增加同一方法，`PlayerEngine` 仍通过 extension 满足协议。
- `restoreCurrent(_:)` 保持只有 `current = music` 与 `errorMessage = nil`，不新增锁屏元数据调用。
- `play(_:url:)` 保持原行为，继续全量 `nowPlaying.update(...)`。

### PlaybackController

- 在 `hydrateCurrentCover(for:at:)` 中，现有的防串歌校验全部通过后：
  1. `queue[index] = hydrated`
  2. `player.restoreCurrent(hydrated)`
  3. `player.refreshNowPlayingArtwork(hydrated)`
- 调用必须位于防串歌 guard 之后，避免切歌后旧解析结果覆盖新歌封面。
- `loadAndPlayCurrent()` 的 `player.play → seek → loadLyric → loadingSongID = nil → await hydrateCurrentCover` 顺序保持不变。

## 数据流与错误处理

- 起播时：原始歌曲对象进入 `player.play`，锁屏先用原始 `picUrl`。
- hydration 成功且 `hydrated.picUrl != song.picUrl` 时才刷新锁屏 artwork；构造带新 `picUrl` 的 `MusicInfo`，更新队列与当前展示对象后触发刷新。
- 封面 URL 为空、解析器返回 nil、下载失败、图片数据无效：不写锁屏 artwork，不影响播放，不产生占位图。
- 用户在下载过程中切歌或任务被取消：切歌时新的 `play` 会取消旧 `artworkTask`；hydration 阶段的防串歌 guard 也会拦截过期解析结果，不触发锁屏刷新。
- 用户关闭通知封面显示：`loadArtworkIfNeeded()` 现有 guard 拦截，不下载。
- 下载成功时只写 artwork；播放进度继续由 `PlayerEngine.observePlayer()` 的 periodic observer 刷新。

## 文件范围

- 修改：`LxMusic/Core/Player/NowPlayingController.swift`
- 修改：`LxMusic/Core/Player/PlayerEngine.swift`
- 修改：`LxMusic/Core/Playback/PlaybackController.swift`
- 修改：`LxMusicTests/PlaybackControllerTests.swift`
- 修改：`LxMusicTests/PlayerEngineTests.swift`
- 不修改：`LxMusic/Features/Player/NowPlayingView.swift`
- 不修改：`LxMusic/Core/OnlineSources/**`
- 不修改：`LxMusic/Resources/lang/*.json`
- 不修改：`LxMusic/Resources/music-sdk.js`、`Vendor/music-sdk/**`、`Tools/music-sdk/**`

## 测试策略

- 采用 TDD：先写失败测试，确认 RED，再实现，最后 GREEN 与全量验证。
- `PlaybackControllerTests.swift`：
  - `FakePlayer` 实现新增协议方法并记录 `refreshNowPlayingArtwork` 调用与 URL。
  - 新增 `FakeCoverResolver`，返回测试封面 URL。
  - 新增行为测试：hydration 后 `queue`、`player.current` 和锁屏刷新调用都使用解析出的 URL；锁屏刷新发生在 `restoreCurrent` 之后。
  - 扩展现有源码守卫：hydration helper 中包含 `player.refreshNowPlayingArtwork(hydrated)`。
  - 保留断言：`restoreCurrent` 不含 `nowPlaying.update(`。
- `PlayerEngineTests.swift`：
  - 新增源码守卫：新方法只调用 `nowPlaying.updateArtworkURL(`。
  - 断言新方法不含 `nowPlaying.update(` 或 `refresh(elapsed:`。
- 在 `PlayerEngineTests.swift` 增加 `NowPlayingController` 源码守卫：
  - 断言存在 `updateArtworkURL` 入口。
  - 断言 artwork 完成回调写入 `MPNowPlayingInfoCenter.default().nowPlayingInfo`。
  - 断言 artwork 完成回调不再调用 `refresh(elapsed:)`。
- 全量测试应通过；若测试数量变化，以实际总数为准，要求 0 failures。

## 验证与交付

- 目标测试 RED → GREEN。
- 全量 `xcodebuild test` 通过。
- 按 README 流程重建未签名 arm64 IPA：`DongTingYinYue-unsigned.ipa`。
- `unzip -tq` 校验 IPA。
- 核对用户手改仍保留：
  - 播放页黑胶阴影 `.shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 0)`。
  - 三个语言文件的 `app_name` / `app_name_suffix`。
- 真机或模拟器验收：
  - 播放列表中的 kg/kw 歌曲后，锁屏/控制中心显示解析出的真实封面。
  - 解析慢时先出声，封面后到，不阻塞播放。
  - 切歌后锁屏不残留上一首封面。
  - 播放进度不跳回 0，速率与暂停行为不变。
  - 无封面或解析失败时锁屏保持无 artwork。
- 不执行 `git add` / `git commit`。

# iOS UI 重构设计（Sprint 1）

日期：2026-11-15
状态：已批准

## 背景

当前界面全部基于系统默认 `List`，只有底部 MiniPlayer，没有全屏播放页。`RootView` 把
`.safeAreaInset` 挂在 `TabView` 外层，导致 MiniPlayer 顶掉 TabBar，播放时底部导航消失。

目标是对齐 Android 版 lx-music-mobile 的导航结构，并参考网易云音乐 9.6.22 的视觉语言：
浏览页保留底部导航，播放使用沉浸式全屏页。

## 目标

1. 浏览页播放时 TabBar 始终可见，MiniPlayer 固定在 TabBar 上方。
2. 点击 MiniPlayer 进入全屏播放页，支持收起。
3. 播放页包含黑胶封面、歌词、进度拖动、上一首/播放暂停/下一首、循环模式、播放队列。
4. 建立可复用的设计系统（颜色、间距、通用组件）。
5. 歌词优先来自用户自定义音源，失败回退内置 musicSdk。

## 非目标（后续 Sprint）

- 搜索页、歌单列表/详情、排行榜、音乐库、设置页的完整重设计。
- 歌词逐字（lxlyric）与桌面歌词。
- 收藏、下载、评论区。

## 架构

### 导航层

- `RootView` 继续使用 `TabView`，四个 Tab 不变。
- MiniPlayer 通过每个 Tab 内容（`NavigationView` 内部）的
  `.safeAreaInset(edge: .bottom)` 注入，避免覆盖 TabBar。
- 播放页由 `RootView` 状态驱动 `.fullScreenCover`，MiniPlayer 点击置为 true。
- 播放页内部提供向下箭头与下滑手势关闭。

### 播放页

`NowPlayingView`（`Features/Player/`）：

- 背景：封面模糊 + 黑色遮罩。
- 顶部栏：收起按钮、歌曲名/歌手、更多占位。
- 内容区：`ArtworkView` 与 `LyricView` 通过点击/滑动手势切换。
- 进度：细线 Slider，拖动时暂停时间更新，松手 seek。
- 控制：上一首、播放/暂停、下一首；循环模式按钮；播放列表按钮。
- 播放列表：`PlayerQueueSheet`，列出 `PlaybackController.queue`，当前项高亮。

### 设计系统

`LxMusic/DesignSystem/`：

- `Theme.swift`：`Color.lxRed`、背景/分组/文字语义色，统一圆角与间距常量。
- `PrimaryButton`、`Chip`、`CoverImage`、`SongRowView`（供搜索/歌单复用）、
  `EmptyStateView`、`SectionHeader`。

### 歌词

- 协议 `LyricProviding`：`func lyric(for song: MusicInfo) async throws -> Lyric?`。
- `LyricService` 组合两个来源，按顺序尝试：
  1. 自定义音源：`ScriptSourceManager.lyric(for:)` → `SourceRuntime.lyric(...)`。
  2. 内置 musicSdk：`MusicSDKRuntime` 调用 `source.getLyric(legacyObject, true)`。
- `SourceRuntime` 新增 `lyric(source:musicInfo:)`，复用 request/response 通道，
  payload 的 `action` 为 `lyric`。
- `entry.js` 支持 `module == "root"` 时直接调用 `sources[source][method]`，
  以便统一调用各平台 `getLyric(legacyMusicInfo, true)`。
- `Lyric` 模型：`lines: [LyricLine]`（可选翻译）、`plainText` 用于降级显示。
- `LyricParser` 纯函数：解析 `[mm:ss.xx]`/`[mm:ss.xxx]`，一行多时间标签展开，
  合并 `tlyric` 相同时间点，忽略 `[ti:]` 等元数据与空行。
- `PlaybackController` 新增 `@Published private(set) var lyric: Lyric?` 和
  `lyricError`；播放成功后异步加载，切歌时取消上一任务。

### MiniPlayer

- 高度约 52pt，封面 40pt、歌名/歌手两行、播放/暂停、下一首。
- 顶部 1pt 进度线（`state.currentTime / duration`）。
- 点击非按钮区域进入播放页。

## 数据流

1. 用户播放歌曲 → `PlaybackController.play(queue:startingAt:)`。
2. 获取 URL 成功后 `PlayerEngine.play`，并行请求歌词。
3. 歌词请求优先自定义源，失败回退内置源；两者都失败则显示「暂无歌词」。
4. 播放页监听 `PlayerEngine.state.currentTime`，驱动歌词高亮与滚动。

## 错误处理

- URL 获取失败：保持现有 `errorMessage` 弹窗。
- 歌词失败：不打断播放，播放页显示「暂无歌词」。
- 播放页在无当前歌曲时直接关闭/显示占位。

## 测试

- `LyricParser`：普通 LRC、一行多标签、翻译合并、空歌词、异常输入。
- `LyricService`：自定义源成功、自定义源失败回退内置源、全部失败返回 nil。
- `SourceRuntime`：lyric 请求 payload 与返回值解析。
- `PlaybackController`：加载歌词、切歌取消、歌词失败不影响播放。
- UI 层仅做构建与模拟器启动验证（无 UI 测试框架）。

## 完成定义（Sprint 1）

- 全量测试通过。
- 模拟器构建、安装、启动成功，播放时 TabBar 可见。
- 播放页可打开/收起、歌词加载与滚动、队列切换正常。
- 更新 README 与迭代记录，打包新 ipa。

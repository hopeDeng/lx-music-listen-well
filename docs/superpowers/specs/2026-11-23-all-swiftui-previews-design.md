# 全量 SwiftUI 预览覆盖 —— 设计文档

日期：2026-11-23
状态：已批准，进入实施
前置：`2026-11-23-swiftui-preview-support-design.md` 已落地（ENABLE_PREVIEWS、AppContainer(preview:)、PreviewSupport、5 个核心 View 预览）。

## 1. 目标

给工程内所有 SwiftUI View / ViewModifier 结构体添加 `#Preview`，使 Xcode Canvas 中任意视图文件都能直接渲染预览。

- 当前共 87 个目标（含 5 个已有预览），需新增 82 个。
- 包括 `private` 内部组件与 `ViewModifier`。
- 预览不访问真实用户数据、网络、JS SDK 或系统能力。

## 2. 用户裁定

- 范围选择 A：全部 88 个（含 private 内部组件与 ViewModifier），每个结构体都有独立 `#Preview`。
- 实现基于已批准的 PreviewSupport 扩展方案。

## 3. 架构与组件

### 3.1 PreviewSupport 扩展

文件：`LxMusic/App/PreviewSupport.swift`

新增能力：
- 示例数据工厂：`previewSong`、`previewMusicInfo`、`previewOnlineList`、`previewComment`、`previewLyric`、`previewTheme` 等。
- 快捷构造：`previewPlayback()`、`previewSearchViewModel()`、`previewSongListViewModel()`、`previewCommentModel()` 等，内部使用 `AppContainer(preview:)` 或 fake service。
- 保留 `PreviewContainer.make()`、`PreviewEnvironment`、`PreviewFakeSearchService`、`PreviewFakeSongListService`。
- 所有对象在主线程构造，隔离 UserDefaults 与临时目录。

### 3.2 预览声明规则

- 每个结构体在其所属 Swift 文件末尾追加一个 `#Preview`。
- 同一文件含多个结构体时，按声明顺序追加多个 `#Preview`。
- `private` 组件在同文件内直接构造（宏与结构体同文件，可访问）。
- `ViewModifier` 用 `AnyView(示例内容.modifier(Modifier()))` 或等效方式预览。
- 需要回调参数的 View 传空闭包 `{ }`；需要 `@State` 绑定的用本地 `@State` 包装。
- 需要环境对象的统一用 `.previewEnvironment(container)` 或单独注入。
- 在线服务参数一律用 fake，不发真实请求。

### 3.3 文件分布（按目录）

- `App/`：RootView
- `DesignSystem/`：BrandMark、Components（19 个）、LxScreenBackground、LxFontShadow、其他 modifier
- `Navigation/`：DrawerMenu、DrawerTabShell、LxPlayerBar
- `Features/Comment/`：CommentView + 7 个 private 组件
- `Features/Components/`：MultipleModeBar、OnlineListView、OnlineSongRow、SongMenuSheet、AddToPlaylistSheet 等
- `Features/Leaderboard/`：BoardsDrawer、LeaderboardView
- `Features/Library/`：LibrarySongRow、ListManageMenu、ListSortSheet、ListMusicSearchOverlay、MineView、MusicPositionSheet、MusicToggleSourceSheet、MyListDrawer、PlaylistNameSheet
- `Features/Player/`：LyricView、NowPlayingView、PlayerQueueSheet、PlayerSettingPopup、TimeoutExitSheet
- `Features/Search/`：SearchBlankView、FlowLayoutContent、SearchView、TipSearchOverlay
- `Features/Settings/`：AboutView、BasicSettingsGroup、DislikeEditSheet、OtherSettingsGroups（7 个）、PactModal、PlayerSettingsGroup、SettingsComponents（4 个）、SettingsView、SourceManagerView、SyncModeModal、ThemeGridPicker、VersionModal
- `Features/SongList/`：OpenSongListSheet、SongListCardGrid、SongListCategoryView、SongListDetailView、SongListTagDrawer

## 4. 数据流

```
#Preview → PreviewSupport 工厂/示例数据 → View 构造 → .previewEnvironment(container) → Canvas
```

## 5. 错误处理

- 无法独立构造的 View（极少数依赖系统对象）用最小可用实例 + 空回调，保证编译与渲染不崩。
- 单个预览失败不影响其他预览与生产构建；可单独调整该 `#Preview`。

## 6. 测试策略

- 源码级测试 `PreviewCoverageTests.swift`：
  - 遍历 `LxMusic/**/*.swift`，识别 `struct X: View` / `struct X: ViewModifier` 声明。
  - 对每个含声明的文件，断言 `#Preview` 出现次数 ≥ 该文件内 View/ViewModifier 结构体数量。
  - 断言每个新增预览的构造参数不含真实网络调用。
- Debug 构建零错误。
- 全量单元测试通过（除已知基线的 2 个 PlaybackController 失败）。
- Canvas 人工验证交由用户。

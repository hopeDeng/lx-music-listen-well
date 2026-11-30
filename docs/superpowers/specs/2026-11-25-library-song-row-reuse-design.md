# LibrarySongRow 复用与竖向三点设计

**日期：** 2026-11-25

**目标：**
- 移除 `LxPlayerBar.swift:108` 的 `.padding(.top, 6)`，并同步调整对应测试。
- 把 `OnlineListView` 中使用的 `OnlineSongRow` 全部改为 `LibrarySongRow`，同时保留现有在线列表行为。
- 把 `LibrarySongRow` 右侧的横向 `ellipsis` 改为与 `OnlineSongRow` 完全一致的竖向 `Text("⋮")`。

## 背景与现状

- `OnlineSongRow` 仅被 `OnlineListView.swift:58` 业务实例化；另有自身 `#Preview` 和测试 guardrail。
- `LibrarySongRow` 目前未被业务 Swift 文件实例化，仅有自身 `#Preview`。
- `OnlineSongRow` 展示序号、歌名、音质、音源、歌手/专辑、时长，支持多选、长按和菜单外抛；右侧是竖向 `Text("⋮")`。
- `LibrarySongRow` 展示封面、歌名、音源、歌手，内置收藏/下一首播放/分享/移除菜单；右侧是横向 `Image(systemName: "ellipsis")`。
- `MusicInfo.init(onlineSong:)` 已存在，可把 `OnlineSong` 转为 `LibrarySongRow` 所需的 `MusicInfo`。

## 已确认决策

- `OnlineListView` 改用 `LibrarySongRow`，但保留在线列表行为：序号、音质、音源、歌手/专辑、时长、多选、长按和 `SongMenuSheet`。
- `LibrarySongRow` 右侧三点完全照搬 `OnlineSongRow`：竖向 `Text("⋮")`，16pt，`c-350`，左右 16pt，撑满行高。
- `OnlineSongRow.swift` 保留，不被业务引用；其现有测试保留。
- 删除 `LxPlayerBar.swift` 当前第 108 行 `.padding(.top, 6)`，并同步更新 `testPlayerBarSitsFlushAtBottom`。
- 不执行 git commit。
- 完成后重新打包巨魔 IPA，并在打包后让系统睡眠。

## 架构与组件设计

### LibrarySongRow 扩展

- 新增样式枚举：
  - `LibrarySongRowStyle.library`：现有库内封面行。
  - `LibrarySongRowStyle.online`：在线列表行，视觉与行为对齐当前 `OnlineSongRow`。
- `LibrarySongRow` 增加以下可选参数，并提供默认值，避免影响现有库内调用：
  - `style: LibrarySongRowStyle = .library`
  - `isLoved: Bool = false`
  - `showSource: Bool = true`
  - `isSelected: Bool = false`
  - `onPlay: () -> Void = {}`
  - `onPlayNext: () -> Void = {}`
  - `onToggleLove: () -> Void = {}`
  - `onTap: (() -> Void)? = nil`
  - `onLongPress: (() -> Void)? = nil`
  - `onMenu: (() -> Void)? = nil`
- 增加 `@EnvironmentObject private var themeManager: LxThemeManager` 与 `settings: LxSettings`，用于在线样式颜色、`list.isShowAlbumName` 和 `list.isShowInterval`。
- 增加 `@State private var longPressTriggered = false`，仅在 `.online` 样式使用。

### 渲染分支

- `.library` 样式保留当前封面、歌名、`SourceBadge`、歌手、内置 `Menu` 和 `isLoading` 进度态；`Menu` 的 label 改为竖向三点。
- `.online` 样式按 `OnlineSongRow` 当前结构渲染：
  - 序号宽 38、13pt、`c-300`。
  - 歌名 15pt、`c-font`。
  - 第二行依次为音质徽章、可选音源、歌手/专辑；音质用 `LxQualityBadge.from(song.meta)`。
  - 时长由 `settings.bool("list.isShowInterval")` 控制。
  - 行高 54，选中背景 `c-primary-background-hover`。
- `.online` 样式的可点区使用非排他 `onLongPressGesture` + `onTapGesture` + `longPressTriggered` 抑制长按后误触。
- `.online` 样式的三点按钮调用 `onMenu?()`，由 `OnlineListView` 继续弹出 `SongMenuSheet`。
- `.library` 样式的三点仍是 `Menu`，但 label 改为同一个竖向三点视图。

### OnlineListView 替换

- `ForEach` 中把 `OnlineSongRow(...)` 替换为：
  - `song: MusicInfo(onlineSong: song)`
  - `style: .online`
  - `index: index`
  - `showSource: effectiveShowSource`
  - `isSelected: isMultiSelect && model.selected.contains(index)`
  - `onTap: { handleTap(index) }`
  - `onLongPress: { handleLongPress(index) }`
  - `onMenu: { menuSong = song }`
- 保持 `OnlineListView` 的 `songs: [OnlineSong]` 公共接口不变，所有现有调用方无需改动。
- 保持 `SongMenuSheet`、多选栏、加载更多、跳转和头部逻辑不变。

## 文件范围

- 修改：`LxMusic/Features/Library/LibrarySongRow.swift`
- 修改：`LxMusic/Features/Components/OnlineListView.swift`
- 修改：`LxMusic/Navigation/LxPlayerBar.swift`
- 修改：`LxMusicTests/GlobalLayoutTests.swift`
- 保留不改：`LxMusic/Features/Components/OnlineSongRow.swift`
- 保留用户手改：三份语言文件中的 `app_name` / `app_name_suffix`，以及 `NowPlayingView.swift` 中黑胶阴影 `radius: 3, x: 0, y: 0`。

## 测试策略

- 更新 `testPlayerBarSitsFlushAtBottom`：断言 `.padding(.top, 6)` 不存在，`.padding(.bottom, 14)` 不存在，`.ignoresSafeArea(edges: .bottom)` 存在。
- 新增 `testOnlineListViewUsesLibrarySongRow`：断言 `OnlineListView.swift` 含 `LibrarySongRow(` 且不含 `OnlineSongRow(`。
- 新增 `testLibrarySongRowUsesVerticalDots`：断言 `LibrarySongRow.swift` 含 `Text("⋮")`、`.font(.system(size: 16))`、`c-350`、`.padding(.horizontal, 16)`，且不含 `Image(systemName: "ellipsis")`。
- 新增 `testLibrarySongRowSupportsOnlineStyle`：断言存在 `LibrarySongRowStyle`、`.online`、`onLongPressGesture`、`onTapGesture`、`longPressTriggered`，且不含 `exclusively(before:`。
- 保留 `testOnlineSongRowUsesNonExclusiveGestures`，因为 `OnlineSongRow.swift` 仍保留。
- 实现采用 TDD：先 RED，再 GREEN，最后全量验证。

## 验证与交付

- 定向测试：`GlobalLayoutTests`。
- 全量测试：`xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14'`。
- 模拟器构建：`xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' build`。
- 打包：按 `README.md` 的无签名 IPA 流程重建 `DongTingYinYue-unsigned.ipa`，并用 `unzip -tq` 校验。
- 完成后停止防睡眠进程，并让系统睡眠。
- 不执行 git commit。

## 明确不做

- 不删除 `OnlineSongRow.swift`，不改动其现有实现和测试。
- 不新增 Swift 源文件，因此实现阶段不需要 `xcodegen generate`；打包阶段按 README 执行。
- 不改变 `OnlineListView` 对外的 `songs: [OnlineSong]` 接口。
- 不改变语言文件和用户手动调整的播放页阴影。

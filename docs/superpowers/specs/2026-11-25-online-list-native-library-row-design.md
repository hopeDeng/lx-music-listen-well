# 在线列表改用库内原生 LibrarySongRow 设计

**日期：** 2026-11-25

**目标：**
- 修正上一轮替换只换组件、不换视觉的问题：排行榜、歌单详情、我的列表、搜索歌曲四个业务列表统一显示 `LibrarySongRow` 的库内原生封面行。
- 删除在线行的双轨实现，让 `LibrarySongRow` 只保留一种库内样式与行内菜单。
- 删除 `OnlineListView` 的长按多选、`MultipleModeBar` 和 `SongMenuSheet` 外抛菜单链路。
- 完成后完整验证、重建巨魔 IPA，并让系统睡眠。

## 背景与根因

- 上一轮已在 `LxMusic/Features/Components/OnlineListView.swift:58` 把 `OnlineSongRow` 替换为 `LibrarySongRow`。
- 但同处传入 `style: .online`，而 `LibrarySongRow.swift:136-211` 的 `.online` 分支刻意复刻旧 `OnlineSongRow`：序号 + 歌名 + 音质/音源/歌手/时长，没有封面。
- 真机反馈“没有替换”的根因不是漏改页面、工程引用错误或 IPA 过期：
  - 5 个 `OnlineListView(` 调用点均进入同一组件。
  - `LxMusic.xcodeproj/project.pbxproj` 已包含 `OnlineListView.swift`、`LibrarySongRow.swift`、`OnlineSongRow.swift` 的 Sources。
  - 构建产物二进制中可检索到 `LibrarySongRow`。
- 因此本次需要推翻上一轮“保留在线视觉与交互”的决策，改为真正的库内原生行。

## 已确认决策

- 范围：全部业务列表，即排行榜、歌单详情、我的列表、搜索歌曲；`OnlineListView` 预览随代码一起更新，仅用于编译和预览。
- `LibrarySongRow` 删除 `LibrarySongRowStyle` 枚举与 `.online` 分支，只保留库内封面行。
- 行内 ⋮ 菜单保留库内原生能力：收藏/取消收藏、下一首播放、分享，以及合法的“从歌单移除”。
- 移除在线列表长按多选、`MultipleModeBar`、`SongMenuSheet` 外抛菜单及其批量操作；旧批量稍后播放/批量添加不再提供。
- 行内点击沿用 `list.isClickPlayList` 设置：整队列播放或单曲播放。
- 保留 `OnlineSongRow.swift` 文件及其测试，但业务不再使用。
- 保留用户手动修改：
  - `LxMusic/Features/Player/NowPlayingView.swift` 中黑胶阴影 `radius: 3, x: 0, y: 0`。
  - `LxMusic/Resources/lang/en-us.json` 的 `app_name: "Listen Well"`、`app_name_suffix: "LX"`。
  - `LxMusic/Resources/lang/zh-cn.json` 的 `app_name: "动听音悦"`、`app_name_suffix: "洛雪"`。
  - `LxMusic/Resources/lang/zh-tw.json` 的 `app_name: "動聽音悅"`、`app_name_suffix: "洛雪"`。
- 不执行 `git add` / `git commit`。

## 架构与组件设计

### LibrarySongRow 单一库内行

- 删除：
  - `enum LibrarySongRowStyle`
  - `var style`
  - `onlineRow`
  - `badge`、`singerText`、`longPressTriggered`
  - `onTap`、`onLongPress`、`onMenu`、`isSelected`
  - `@EnvironmentObject private var settings: LxSettings`
- 保留：
  - `@EnvironmentObject private var themeManager: LxThemeManager`，供竖向三点颜色 `c-350` 使用。
  - `@State private var showShare`
  - `song`、`index`、`isCurrent`、`isLoading`、`isLoved`、`showSource`、`onPlay`、`onPlayNext`、`onToggleLove`、`onRemove`、`removeTitle`
- `libraryRow` 调整：
  - 序号从 `index` 改为 `displayIndex`，即 `index + 1`，避免首行显示 0。
  - `SourceBadge` 按 `showSource` 条件显示；默认 `showSource = true`。
  - 封面仍为 `CoverImage(url: song.picUrl, size: 46, radius: 10, seed: song.id)`。
  - ⋮ 仍为竖向 `Text("⋮")`，16pt、`c-350`、`.padding(.horizontal, 16)`、撑满行高。
  - `Menu` 内容仍为收藏/取消收藏、下一首播放、分享、可选移除。
  - `showShare` 继续驱动当前 `ShareSheet`。

### OnlineListView 精简

- 删除：
  - `@State private var model = MultiSelectModel()`
  - `@State private var menuSong: OnlineSong?`
  - `@Binding var isMultiSelect: Bool`
  - `selectedSongs`
  - `MultipleModeBar` 展示
  - `.sheet(item: $menuSong) { SongMenuSheet(...) }`
  - `.onChange(of: songs)` 中清理越界选中的逻辑
  - 多选时的底部额外 padding
  - `handleTap` 中的多选分支、`handleLongPress`、`exitMultiSelect`
- 保留：
  - `songs`、`status`、`showSource`、`playback`、`listID`、`jumpToIndex`、`onLoadMore`、`onRefresh`、`header`、`showsBuiltInHeader`
  - `OptionalRefresh`、footer、滚动到底加载更多、跳转定位
  - `list.isClickPlayList` 播放决策
- 新增：
  - `@EnvironmentObject private var library: UserLibraryStore`
  - 私有 `play(_ index: Int)`，只处理按设置整队列播放或单曲播放。
  - 私有 `removeAction(for:)`：仅当 `listID != nil`，且不是 `UserLibraryStore.loveID`、不是 `UserLibraryStore.tempID` 时，返回 `library.remove(info, from: listID)`；否则返回 nil。
- `ForEach` 中每行改为：
  - `song: MusicInfo(onlineSong: song)`
  - `index: index`
  - `showSource: effectiveShowSource`
  - `isCurrent`：与 `playback.current` 按 `id + source` 比较
  - `isLoading`：`playback.loadingSongID == info.id`
  - `isLoved`：`library.isLoved(info)`
  - `onPlay`：`play(index)`
  - `onPlayNext`：`playback.playNext(info)`
  - `onToggleLove`：`library.toggleLove(info)`
  - `onRemove`：由 `removeAction(for:)` 提供
  - `removeTitle`：`"从歌单移除"`

### 调用点清理

- `LxMusic/Features/Leaderboard/LeaderboardView.swift`：删除 `OnlineListView(isMultiSelect:)` 参数和无用 `@State private var isMultiSelect`。
- `LxMusic/Features/SongList/SongListDetailView.swift`：同上。
- `LxMusic/Features/Library/MineView.swift`：同上，并删除 `selectList(_:)` 中的 `isMultiSelect = false`。
- `LxMusic/Features/Search/SearchView.swift`：同上，并删除 `onChange(of: viewModel.source/mode)` 中重置 `isMultiSelect` 的两行；如果 `onChange` 修饰器整体无剩余逻辑则一并删除。
- `OnlineListView.swift` 预览：删除 `isMultiSelect: .constant(false)`。

## 文件范围

- 修改：`LxMusic/Features/Library/LibrarySongRow.swift`
- 修改：`LxMusic/Features/Components/OnlineListView.swift`
- 修改：`LxMusic/Features/Leaderboard/LeaderboardView.swift`
- 修改：`LxMusic/Features/SongList/SongListDetailView.swift`
- 修改：`LxMusic/Features/Library/MineView.swift`
- 修改：`LxMusic/Features/Search/SearchView.swift`
- 修改：`LxMusicTests/GlobalLayoutTests.swift`
- 保留不改：`LxMusic/Features/Components/OnlineSongRow.swift`
- 保留用户手改：三份语言文件的 `app_name` / `app_name_suffix`，以及 `NowPlayingView.swift` 中黑胶阴影。

## 测试策略

- 采用 TDD：先修改测试产生 RED，再实施 GREEN，最后全量验证。
- 更新 `testOnlineListViewUsesLibrarySongRow`：
  - 断言含 `LibrarySongRow(` 与 `MusicInfo(onlineSong: song)`。
  - 断言不含 `style: .online`、`OnlineSongRow(`、`MultiSelectModel`、`MultipleModeBar`、`SongMenuSheet`、`isMultiSelect`。
  - 断言含 `library.isLoved(info)`、`library.toggleLove(info)`、`playback.playNext(info)`。
- 更新 `testLibrarySongRowUsesVerticalDots`：保持竖向三点断言。
- 替换 `testLibrarySongRowSupportsOnlineStyle` 为单一库内样式守卫：
  - 断言不含 `enum LibrarySongRowStyle`、`onlineRow`、`onLongPressGesture`、`exclusively(before:`。
  - 断言含 `CoverImage`、`SourceBadge`、`Menu`、`Text("⋮")`、`if showSource`、`displayIndex`。
- 新增 `testOnlineListCallSitesUseNativeLibraryRow`：
  - 检查四个业务调用点不含 `isMultiSelect: $isMultiSelect`。
  - 检查四个业务页面不含 `@State private var isMultiSelect`。
- 保留 `testOnlineSongRowUsesNonExclusiveGestures`，因为 `OnlineSongRow.swift` 仍存在。

## 验证与交付

- 定向测试：`LxMusicTests/GlobalLayoutTests.swift` 全部通过。
- 全量测试：`xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14'`。
- 模拟器构建：`xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' build`。
- 打包：按 `README.md` 的无签名 IPA 流程重建 `DongTingYinYue-unsigned.ipa`，并用 `unzip -tq` 校验。
- 交付后停止防睡眠进程，并让系统睡眠。
- 不执行 git commit。

## 明确不做

- 不删除 `OnlineSongRow.swift`，不改动其实现和现有测试。
- 不保留 `.online` 样式，不保留在线列表的批量多选与 `SongMenuSheet`。
- 不在行内菜单补回音源详情、不喜欢、清缓存等旧菜单项。
- 不新增 Swift 源文件；打包阶段按 README 执行 `xcodegen generate`。
- 不改变语言文件和用户手动调整的播放页阴影。

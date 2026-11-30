# iOS 图标、关于页、播放页歌词与手势修复设计（2026-11-24）

## 背景与目标

用户提出 7 项改动，按敏捷方式拆为 4 个 story 交付：

1. 用 `/Users/hope_deng/works/mine/lx-music/icon/SoundIsle-icon.png` 更新 App 图标。
2. `NowPlayingView.swift` 的 `lyricHeight` 自动计算，占满黑胶唱片与播放进度条之间的空间。
3. 关于页“支持开发者”改为“关注开发者”，展示 `/Users/hope_deng/works/mine/lx-music/icon/douyin-code.JPG`，图片尽量宽并按比例自适应高度。
4. 关于页顶部图标换成 `SoundIsle-icon.png`。
5. 搜索页“歌曲/歌单”切换移到顶部导航栏左边。
6. 我的列表、排行榜上下滚动和左右滑动难触发，检查并修复。
7. 歌单详情歌曲列表上下滚动难触发，检查并修复。

## 已确认决策（用户选择）

- App 图标：覆盖现有 `AppIcon.appiconset` 内各尺寸图片，不改 Asset Catalog 名称或工程构建设置。
- 歌词区：保留黑胶与歌词、歌词与进度条之间各 10pt 间距；歌词高度取中间区剩余空间，最小 60pt。
- 二维码：保留关于页卡片，二维码撑满卡片内宽，高度按 750×1120 比例自动计算；标题为“关注开发者”。
- 搜索切换：放在 `DrawerTabShell.topBar` 左侧，仅搜索页且无详情返回按钮时显示；搜索页自身不再渲染独立类型行。
- 手势修复：采用原地最小改动；先写 RED guardrail 测试，再拆掉行内排他手势。

## 用户手动修改保护

当前工作树有以下用户手动修改，实施时必须保留：

- `LxMusic/Features/Player/NowPlayingView.swift:223` 黑胶阴影已改为 `radius: 3, x: 0, y: 0`，不得回退。
- 三份语言文件的 `app_name` / `app_name_suffix` 已改，不得回退或覆盖。

## Story 1：图标与关于页资源

文件与资源：

- `LxMusic/Assets.xcassets/AppIcon.appiconset/`
  - 用 `SoundIsle-icon.png` 覆盖现有 9 个槽位：`AppIcon-20@2x.png`（40×40）、`AppIcon-20@3x.png`（60×60）、`AppIcon-29@2x.png`（58×58）、`AppIcon-29@3x.png`（87×87）、`AppIcon-40@2x.png`（80×80）、`AppIcon-40@3x.png`（120×120）、`AppIcon-60@2x.png`（120×120）、`AppIcon-60@3x.png`（180×180）、`AppIcon-1024.png`（1024×1024）。
  - `Contents.json` 与 `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` 不变。
- `LxMusic/Assets.xcassets/soundisle-logo.imageset/`
  - 新增资源，使用 `SoundIsle-icon.png`。
- `LxMusic/Assets.xcassets/douyin-code.imageset/`
  - 新增资源，使用 `douyin-code.JPG`。
- `LxMusic/Features/Settings/AboutView.swift`
  - `appHeader` 顶部占位渐变与“动”字替换为 `Image("soundisle-logo")`，保持 96×96。
  - `donateCard` 标题改为“关注开发者”。
  - 删除 168×168 虚线框、SF Symbol `qrcode` 与“打赏二维码占位”。
  - 二维码改为 `Image("douyin-code").resizable().scaledToFit().frame(maxWidth: .infinity)`，由卡片内边距控制最大宽度。
  - 说明文案改为“打开抖音扫一扫，关注开发者”。

不新增源文件；资源加入现有 Asset Catalog，无需修改 `project.yml` 或 `project.pbxproj`。

## Story 2：播放页歌词自动高度

文件：`LxMusic/Features/Player/NowPlayingView.swift`

- `middleStage` 继续用 `GeometryReader`。
- 唱片视觉占位高度按 `side + 32 + 12` 计算（`disc(side:)` 已有外框高度 `side + 32` 与 `.padding(.top, 12)`）。
- 歌词高度：

```swift
let lyricHeight = max(60, geometry.size.height - discOccupiedHeight - 20)
```

- 两个 `Spacer(minLength:)` 都从 `20` 改为 `10`。
- `.frame(height: lyricHeight)` 与 `.clipped()` 保留。
- 只改 `middleStage`；`disc(side:)` 内用户手改的阴影行不动。

`LxMusicTests/PlayerLyricStyleTests.swift` 同步更新：期望 `Spacer(minLength: 10)`，禁止 `Spacer(minLength: 20)` / `8`，并新增断言歌词高度使用剩余空间计算（源码 guardrail）。

## Story 3：搜索切换移入全局顶栏

文件：

- `LxMusic/Navigation/DrawerTabShell.swift`
- `LxMusic/Features/Search/SearchView.swift`
- `LxMusicTests/GlobalLayoutTests.swift`

设计：

- `topBar` 左侧槽位固定宽度 84pt；右侧槽位也固定宽度 84pt，保证标题仍居中。
- 当 `selectedTab == .search && detailChrome.onBack == nil` 时，左侧槽位渲染“歌曲/歌单”切换；否则保留返回按钮或 32pt 占位。
- 切换控件直接绑定 `search.mode`，点击调用 `Task { await search.selectMode(mode) }`。
- `SearchView` 删除 `typeSelector` 属性及 `body` 中的调用；原类型行不再存在。
- 音源选择器与搜索输入框保持原样。

测试：

- `GlobalLayoutTests` 增加 guardrail：`DrawerTabShell.swift` 的 `topBar` 含搜索模式切换标识；`SearchView.swift` 不再含 `private var typeSelector`。
- 保留居中标题与顶部栏高度相关既有断言。

## Story 4：列表手势根因修复

根因证据：

- 我的列表（`MineView`）、排行榜（`LeaderboardView`）、歌单详情（`SongListDetailView`）都复用 `OnlineListView`。
- `OnlineListView` 的每一行由 `OnlineSongRow` 渲染；行左侧可点区使用 `LongPressGesture(minimumDuration: 0.4).exclusively(before: TapGesture())`。
- 这是这些页面中唯一的自定义行手势。排他手势会先占用触摸事件，使嵌套垂直 `ScrollView` 和父级 `TabView.page` 的横滑都需要更大位移才触发。
- `common.homePagination` 默认为 true，分页未被配置关闭，因此不把分页开关当作根因。

文件：`LxMusic/Features/Components/OnlineSongRow.swift`

- 删除 `.gesture(LongPressGesture(...).exclusively(before: TapGesture()))`。
- 改用 `onLongPressGesture` + `onTapGesture`。
- 新增 `@State private var longPressTriggered = false`：
  - 长按成功时置 true 并调用 `onLongPress()`。
  - `onTapGesture` 中若 `longPressTriggered` 为 true 则忽略本次点击并重置；否则调用 `onTap()`。
  - 长按结束时通过 `DispatchQueue.main.asyncAfter(deadline: .now() + 0.1)` 重置标记，避免拖走手指后下一次点击被误吞。
- ⋮ 菜单按钮与行高不变。

测试：

- `LxMusicTests/GlobalLayoutTests.swift` 新增 guardrail：`OnlineSongRow.swift` 不含 `exclusively(before:)`，且包含 `onLongPressGesture` 与 `onTapGesture`。
- 不修改 `PagerScrollConfigurator` 与其现有测试，除非验证后确认仍存在横向滑动问题。

## 非目标

- 不修改 `common.homePagination`、`common.homePageScroll` 或 `PagerScrollConfigurator` 行为。
- 不改变歌曲行高、菜单、多选播放/添加语义。
- 不引入新的第三方库或新页面结构。
- 不回退用户手动修改的阴影与多语言应用名。

## 测试与验收

- 每个 story 先写失败断言（RED），实现后转绿（GREEN）。
- 运行定向测试：
  - `LxMusicTests/PlayerLyricStyleTests`
  - `LxMusicTests/GlobalLayoutTests`
  - 全量测试。
- 运行 simulator build。
- 人工验收：
  - App 图标与新主题图标一致。
  - 播放页歌词填满黑胶与进度条之间空间，上下各 10pt。
  - 关于页顶部为新图标，“关注开发者”二维码按比例满宽显示。
  - 搜索页“歌曲/歌单”位于全局顶栏左侧，标题仍居中。
  - 我的列表、排行榜、歌单详情上下滚动更跟手；首页左右滑动不受影响。

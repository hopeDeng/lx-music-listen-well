# 页面标题居中 + 歌单详情布局调整 设计规格

日期：2026-11-22

## 背景 / 目标

用户提出两类界面调整：

1. 所有页面标题居中。
2. 歌单详情页：
   - 返回改到顶部导航左侧，使用系统自带的 `<`（chevron.left）；
   - 只有歌曲列表滚动，封面、标题、描述等上部内容固定不滚动；
   - 上部布局改为「左侧封面跨行 + 右侧标题/描述（最多三行、去掉描述自带换行）+ 下方收藏歌单/播放全部按钮」。

## 已确认的决策

| 议题 | 决策 |
|---|---|
| 标题居中范围 | 所有自带标题栏都居中；系统 `navigationTitle` 页面不改（iOS 原生已居中） |
| 歌单详情顶栏 | 新增居中标题顶栏 + 左侧系统 `<` 返回；底部按钮栏去掉"返回" |
| 描述换行 | 仅 UI 展示层把 `\n` 替换为空格；数据层与 `OnlineSourceServiceTests` 断言不动；`lineLimit(3)` |
| 固定头部实现 | 拆出固定 header，歌曲列表单独 `ScrollView`；`OnlineListView` 增加 `showsBuiltInHeader` 参数（默认 true，歌单详情传 false） |

## 范围界定

### 需要改动（当前非居中）

- `LxMusic/Navigation/DrawerTabShell.swift`：`topBar` 主 Tab 标题当前 leading，改严格居中，汉堡按钮保持右侧。
- `LxMusic/Features/Player/PlayerQueueSheet.swift`："播放队列"标题当前 leading，改居中（左右对称占位，关闭按钮保持右侧）。
- `LxMusic/DesignSystem/Components.swift`：`AppBar` 标题当前 `.frame(maxWidth: .infinity, alignment: .leading)`，改居中。
- `LxMusic/Features/Player/NowPlayingView.swift`：歌名/歌手标题区当前因左侧 40pt、右侧 80pt 按钮导致偏左，改严格屏幕居中（左右按钮不动）。
- `LxMusic/Features/SongList/SongListDetailView.swift`：新增居中标题顶栏 + 系统返回。

### 不改（已经是居中或不属于页面标题）

- `CommentView`、`PactModal`、`VersionModal`、`SyncModeModal`、`OtherSettingsGroups` 同步历史 sheet、`DislikeEditSheet`、`SourceManagerView`：已经居中。
- 系统 `navigationTitle` 的 sheet / 菜单 / About 页面：iOS 原生居中。
- `SearchView` 音源选择器、`SongListCategoryView` 排序 Tab/标签、`MineView` 列表切换栏、`LeaderboardView` 榜单名按钮、`SettingsView` 分组 Tab：功能性选择器，不是页面标题，保持不动。

## 歌单详情新结构

```
SongListDetailView.body
├── ZStack(alignment: .top)  // toast 覆盖
│   └── VStack(spacing: 0)
│       ├── detailNavBar                 // 固定：系统 < + 居中歌单名，高 44
│       ├── fixedHeader                  // 固定：封面 + 标题/描述 + 收藏/播放全部 + 分隔线
│       └── OnlineListView               // 仅歌曲列表区滚动
│           (showsBuiltInHeader: false)
│       └── overlay(top): toastView
```

### detailNavBar

- 左侧：`NavBackButton(bordered: false)` 或等价 `chevron.left`（系统风格 `<`），tint 用 `c-font`。
- 中间：`Text(displayName)` 严格屏幕居中（左右等宽占位或 overlay 居中技术）。
- 高度 44pt，底部分隔线 `c-border-background`。

### fixedHeader（不滚动）

- 整体 padding 10pt。
- 左：封面 `CoverArt` 70×70、圆角 4、播放量底部半透明黑条覆盖（保持现状）。
- 右：歌单名 14pt `c-font` 单行；描述 13pt `c-font-label`，`lineLimit(3)`，显示前 `replacingOccurrences(of: "\n", with: " ")`，多余空格收紧。
- 下：原 `actionBar` 去掉"返回"，只剩「收藏歌单」「播放全部」两个等宽按钮（样式保持 13pt / padding vertical 12 / `c-button-font`）。
- 底部 1pt 分隔线。

### 描述处理

- 新增计算属性 `displayDescFlat`：
  ```swift
  viewModel.info?.desc.replacingOccurrences(of: "\n", with: " ") ?? ""
  ```
- 数据层 `OnlineModels.clean()` 继续把 `<br>` 等转成 `\n`，`OnlineSourceServiceTests` 断言不变。

## OnlineListView 变更

- 新增参数：`var showsBuiltInHeader: Bool = true`（默认 true，不影响搜索页 / 我的列表等其它调用方）。
- body 中：
  ```swift
  if showsBuiltInHeader, let header {
    header
  }
  ```
- 歌单详情调用改为 `showsBuiltInHeader: false`，不再传 `header`。

## 测试策略（源码级 + 既有单测）

沿用 `GlobalLayoutTests` 的源码断言风格，新增：

1. `testTopBarTitleIsCentered`：`DrawerTabShell.swift` topBar 标题含 `.frame(maxWidth: .infinity)` 且居中断言，汉堡仍在 `Spacer()` 之后。
2. `testAllCustomTitleBarsAreCentered`：遍历上述 5 个文件，断言居中标记存在。
3. `testQueueSheetTitleIsCentered`：`PlayerQueueSheet.swift` 标题含居中 frame。
4. `testSongListDetailHasFixedHeaderAndSystemBack`：
   - 顶层是 `VStack` 含 `detailNavBar` + `fixedHeader` + `OnlineListView`；
   - 含 `NavBackButton` / `chevron.left`；
   - actionBar 不再含 `i18n.t("back")`。
5. `testDescriptionFlattensNewlinesAndLimitsToThreeLines`：含 `replacingOccurrences(of: "\\n", with: " ")` 与 `.lineLimit(3)`。
6. `testOnlineListViewHeaderCanBeHidden`：含 `showsBuiltInHeader` 且 `header` 渲染受其保护。

既有 `LxI18nTests`（back 文案）、`OnlineSourceServiceTests`（数据层换行）继续通过，证明未误改数据层。

## 风险与缓解

- 风险：改 `OnlineListView` 参数影响其它调用方（搜索、我的列表）。缓解：默认值 true + 全量测试。
- 风险：居中改动引入约束歧义导致布局异常。缓解：都用对称占位/overlay 居中，不依赖隐式 intrinsic width。
- 风险：模拟器无歌曲导致歌单详情视觉无法直接验证。缓解：源码级测试 + 用户真机确认。

## 验收标准

- 所有自带标题栏视觉居中；系统 navigationTitle 页面保持原样。
- 歌单详情：顶部左侧 `<` 可返回、中间歌单名居中；封面/标题/描述/按钮固定；只有歌曲列表滚动；描述单行化最多三行；底部只有收藏/播放全部。
- 全量测试 0 失败；iOS 15.4 TrollStore IPA 可安装。

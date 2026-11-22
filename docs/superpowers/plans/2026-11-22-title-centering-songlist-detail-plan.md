# 实施计划：页面标题居中 + 歌单详情布局调整

设计规格：`docs/superpowers/specs/2026-11-22-title-centering-songlist-detail-design.md`

## 任务清单

### T1 所有自带标题栏居中

**改动文件**
- `LxMusic/Navigation/DrawerTabShell.swift`：topBar 标题用 overlay/对称占位严格居中；汉堡按钮保持 `Spacer()` 之后。
- `LxMusic/Features/Player/PlayerQueueSheet.swift`：标题居中，关闭按钮保持右侧。
- `LxMusic/DesignSystem/Components.swift`：`AppBar` 标题 `.frame(maxWidth: .infinity, alignment: .center)`。
- `LxMusic/Features/Player/NowPlayingView.swift`：歌名/歌手区严格屏幕居中，左右按钮不动。

**验证**：源码级断言 + 全量测试。

### T2 OnlineListView 支持隐藏内置 header

**改动文件**
- `LxMusic/Features/Components/OnlineListView.swift`：新增 `showsBuiltInHeader: Bool = true`，`if showsBuiltInHeader, let header` 才渲染。

**验证**：既有搜索/我的列表调用方不受影响，全量测试。

### T3 歌单详情重构

**改动文件**
- `LxMusic/Features/SongList/SongListDetailView.swift`：
  - body 改为 `VStack { detailNavBar; fixedHeader; OnlineListView(showsBuiltInHeader:false) }`；
  - 新增 `detailNavBar`（左侧 `chevron.left` 系统返回 + 居中标题）；
  - `listHeader` 改名为 `fixedHeader`，actionBar 去掉"返回"；
  - `displayDescFlat` 去掉换行 + `.lineLimit(3)`；
  - toast overlay 保持。

**验证**：源码级断言 + 全量测试。

### T4 测试与交付

**改动文件**
- `LxMusicTests/GlobalLayoutTests.swift`：新增标题居中与详情布局断言。
- 全量 `xcodebuild test`；构建 iOS 15.4 Release IPA 并校验层级/签名/哈希。

## 执行方式

每个任务由独立子代理执行，主会话审查 diff 与测试结果；任务间串行，避免并发改同文件。每个任务完成后提交一个语义化 commit。

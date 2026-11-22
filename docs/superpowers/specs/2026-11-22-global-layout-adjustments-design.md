# 全局界面布局调整 —— 设计文档

日期：2026-11-22
状态：已批准，进入实施
前置：Sprint 8 已完成，HEAD `c7dea01`；深色系统文字可读性修复已落地。基线全量 476 测试通过（1 skip）。

## 1. 目标

按用户要求做三处全局布局调整，保持其余结构与交互不变：

1. 顶部侧边菜单（汉堡）按钮从左上移到右上，抽屉面板与其同侧从右滑出。
2. 播放队列按钮从顶栏移到迷你播放器最右侧（下一曲之后）。
3. 迷你播放器贴底，背景覆盖 Home Indicator 区域，控制按钮用额外底部 padding 抬高，避免系统手势抢占点击。

不做：抽屉内容/交互重做、队列 sheet 改动、播放条标题/进度/手势改动、横屏布局。

## 2. 用户裁定（澄清记录）

- **菜单与抽屉同侧在右**：按钮移到右上，抽屉固定从右侧滑出（选项「按钮和抽屉都在右」）。
- **队列不兜底**：队列按钮只保留在迷你播放器最右；无歌曲播放、键盘弹出致播放条隐藏时，不设替代入口（选项「直接移过去，不兜底」）。
- **贴底效果**：以示意图 `margin-bottom:-26px; padding-bottom:14px` 的视觉为准——背景延伸覆盖横条区、按钮抬高避开横条。

## 3. 范围与实现裁定

### T1 菜单按钮与抽屉同侧在右
- `common.drawerLayoutPosition` 默认值 `"left"` → `"right"`（`LxSettings.defaultsMap`）。
- 汉堡按钮位置绑定 `drawerEdge`：当前 topBar 中按钮是 HStack 首项，改为末项（标题 + Spacer 之后），使其与抽屉同侧。`drawerEdge` 本身由该 setting 决定，默认即在右。
- 抽屉的 `ZStack` 对齐与 `.transition(.move(edge: drawerEdge))` 已由 `drawerEdge` 驱动，无需改结构；切换设置后按钮与抽屉始终同侧。
- 更新 `LxSettingsTests` 中默认值断言 `"left"` → `"right"`。

### T2 队列按钮移到迷你播放器最右
- `DrawerTabShell.topBar` 移除 `QueueList` 按钮；shell 的 `onOpenQueue` 回调参数移除（不再由顶栏触发）。
- `LxPlayerBar` 新增 `onOpenQueue: () -> Void` 参数；在 HStack 末尾（下一曲之后）新增队列按钮，复用 `QueueList` 资源，样式沿用顶栏版本（19pt 模板图、`c-font-label`、36×36 热区）。
- `RootView` 移除传给 shell 的 `onOpenQueue`，改为传给 `LxPlayerBar`；`showQueue = true` 行为不变，`PlayerQueueSheet` 不变。
- 无兜底：播放条隐藏时队列入口随之消失（按裁定）。

### T3 迷你播放器贴底 + 抬高按钮
- 保留 `DrawerTabShell` 的 `.safeAreaInset(edge: .bottom, spacing: 0) { LxPlayerBar(...) }` 骨架。
- `LxPlayerBar` 内部：按钮所在 HStack 增加 `.padding(.bottom, 14)`，使控制按钮抬离 Home Indicator 横条；整体背景（含 padding 区）加 `.ignoresSafeArea(.bottom)`，使背景色延伸覆盖横条区，视觉上贴底。
- 顶部进度条、封面、单行标题、播放/暂停、下一曲、长按定位、键盘自动隐藏等行为全部不变。
- 方案选择（已评估）：采用方案 A（safeAreaInset + 内部 padding/ignoresSafeArea）；不采用 overlay + 手动 padding（改动面大、需传高度）、GeometryReader 读 inset（收益有限）。

## 4. 架构与文件

| 文件 | 改动 |
| --- | --- |
| `LxMusic/Core/Settings/LxSettings.swift` | `common.drawerLayoutPosition` 默认值改 `"right"` |
| `LxMusic/Navigation/DrawerTabShell.swift` | 汉堡按钮移到 topBar 末项；移除顶栏队列按钮与 `onOpenQueue` 参数；播放条接线新增 `onOpenQueue` |
| `LxMusic/Navigation/LxPlayerBar.swift` | 新增 `onOpenQueue` 参数与最右队列按钮；按钮行底部 padding +14；背景 ignoresSafeArea(.bottom) |
| `LxMusic/App/RootView.swift` | `onOpenQueue` 从 shell 改传 `LxPlayerBar` |
| `LxMusicTests/LxSettingsTests.swift` | 默认值断言更新 |
| 新增源码级测试 | 校验按钮顺序、队列按钮在播放条、padding/ignoresSafeArea 存在 |

## 5. 测试策略

- TDD：先写源码级断言测试（RED）→ 实现 → GREEN。现有测试多为源码字符串级（如 `DrawerMenuTests`、`LxScreenBackgroundTests`），沿用该模式。
- 断言点：默认 `drawerLayoutPosition == "right"`；`DrawerTabShell` topBar 中汉堡在 Spacer 之后；`LxPlayerBar` 含 `onOpenQueue` 与 `QueueList`；播放条 body 含 `.padding(.bottom, 14)` 与 `.ignoresSafeArea(.bottom)`；顶栏不再含 `QueueList`。
- 全量测试：476+ 通过、0 失败。
- 视觉验证：模拟器浅色/深色截图，确认右上汉堡、播放条最右队列、贴底且按钮不被横条遮挡。
- 交付：iOS 15.4 Release 未签名 IPA（TrollStore 可装），校验 `Payload/LxMusic.app/` 结构、MinimumOSVersion=15.4、无 NSNotFound 符号。

## 6. 风险

- `.ignoresSafeArea(.bottom)` 与 `safeAreaInset` 组合在不同 iOS 版本表现需实测；若背景未覆盖到位，回退为给背景单独加 `ignoresSafeArea(edges: .bottom)` 或调整 inset spacing。
- 队列按钮在播放条隐藏时无入口（用户明确接受）。
- `drawerLayoutPosition` 默认值变更会影响首次安装用户；老用户已持久化的值不变，仍可手动切换。

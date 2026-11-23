# Sprint 8 竖屏 fidelity 补齐 —— 设计文档

日期：2026-11-21
状态：已批准，进入实施
前置：`docs/superpowers/specs/2026-11-20-lx-mobile-replication-design.md`、S1–S7 已完成；基线全量 447 测试通过（1 E2E skip）。

## 1. 目标

在不动大结构的前提下，把 Android `lx-music-mobile` 竖屏界面/交互中尚未对齐的 6 组细节补齐，提升复刻保真度，同时为 Sprint 9（横屏布局、播放核心增强）打基础。

本 Sprint **不做**：横屏布局、罗马音/逐字歌词、全局字号、本地元数据读写、深链、tempPlayList 重构。这些进 Backlog，由后续 Sprint 处理。

## 2. 范围与裁定

### T1 抽屉品牌头与底部按钮
- 头部对齐 `DrawerNav.tsx:60-70`：居中 `LX Music` + logo 图形，图标/文字 28pt、间距 16，色 `c-primary-dark-100-alpha-300`，头部背景 `c-primary-light-700-alpha-500`，上下 padding 对齐 Android（40/50 逻辑像素按 iOS 视觉微调）。
- 底部按 `common.showBackBtn` / `common.showExitBtn` 显隐两项，文案走 i18n `back_home` / `nav_exit`；退出前弹确认 `exit_app_tip`，确认按钮 `list_remove_tip_button`。
- **裁定**：两个按钮在 iOS 均为「返回桌面」语义（退到后台，不强杀）。实现用 `UIApplication.shared.perform(Selector(("suspend")))`，属私有 selector，与本项目 TrollStore 自用分发匹配；不调用 `exit(0)`，避免表现为崩溃或上架风险。
- 交互差异保留 Android 原样：`back_home` 直接退到后台；`nav_exit` 先弹确认框再退到后台。
- 回调链：`RootView → DrawerTabShell → DrawerMenu`；点击后关闭抽屉。

### T2 首页横滑开关（`common.homePageScroll`）
- Android 通过 `PagerView.scrollEnabled` 只禁用户横滑，抽屉程序化切页仍有效（`Main.tsx:253-275`）。
- iOS 保留 SwiftUI `TabView(.page)`，新增视图层级配置器：递归查找底层 `UIScrollView`，按 setting 设置 `isScrollEnabled`；setting 变化时动态响应，不重建 `TabView`（避免丢失各 Tab 状态）。
- 禁止用 `.disabled(true)`（会误禁页面内所有控件）。若 iOS 18 层级查找失败，回退方案是自定义 `UIPageViewController` 包装（记为风险，实施时先验证）。

### T3 播放条三处对齐
- **标题格式**：Android `formatMusicName(download.fileName, name, singer)`：`format.replace('歌手', singer).replace('歌名', name)`，仅首处替换。iOS 改为单行 `Text`，色 `c-font-label`，`lineLimit(1)`；无 `musicInfo.id` 显示空，无 singer 仅显示 name；默认模板 `歌名 - 歌手` 已在 `LxSettings`。
- **长按定位**：Android `Title.tsx:28-32` + `appEvent.ts:173-183` + `Mylist/MusicList/List.tsx:144-159`：长按标题/封面 → 跳到「我的列表」并滚动到当前播放索引。iOS 在 `PlaybackController` 增加播放来源 `currentListID`：我的列表播放传对应列表 id，歌单/榜单播放传 `songlist__{id}` / `board__{id}` 等来源标识，搜索结果等临时队列传 nil。`LxPlayerBar` 长按触发路由切 `.love` tab，`MineView` 设置 `activeListID`，`OnlineListView` 用 `ScrollViewReader` 按 index 定位（按 offset 而非 song.id，因列表允许重复歌曲）。`currentListID` 为 nil（临时/未知来源）时不触发。
- **自动隐藏**：`common.autoHidePlayBar` 开启且键盘弹出时隐藏播放条；监听 `keyboardWillShow/Hide` 通知，`safeAreaInset` 内容随之消隐。

### T4 歌单广场热门标签（hotTag）
- Android `TagInfo` 含 `tags` + `hotTag`（`store/songlist/state.ts:8-24`），UI 顺序固定「默认 → 热门 → 常规分组」（`TagList/List.tsx:36-49`），热门为空不显示。
- iOS Service 现仅读 `object["tags"]`，丢弃 `hotTag`。改为返回 `OnlineSongListTagInfo { tags: [OnlineTag], hotTag: [OnlineTag] }`，协议 `OnlineSongListProviding.songListTags` 同步改签名；缓存 key 不变。
- VM 存 `hotTags`，Drawer 在默认组后插入热门组，标题用 i18n `songlist_tag_hot`（三语键已存在）。

### T5 主题运行时效果
- **设置 UI**：Basic 分组补 4 个开关：`common.isAutoTheme`、`theme.dynamicBg`、`theme.fontShadow`、`theme.hideBgDark`（i18n 键均已存在）。`common.alwaysKeepStatusbarHeight` 行补 helpDesc `setting_basic_always_keep_statusbar_height_tip`（iOS 默认 safe area 已满足该语义，不另加顶部 padding）。
- **isAutoTheme**：`LxThemeManager` 监听系统 `colorScheme`；开启且暗色时强制 `black`（对齐 Android `theme/themes/index.ts:120-122` 的简化策略），亮色恢复手动选择的主题。
- **hideBgDark**：`LxActiveTheme` 暴露 `bgImageName` / `isDark`（`themes.json` 的 `config.extInfo["bg-image"]` 当前不被颜色解析器消费）；暗色主题且该开关开启时不套用静态背景图。
- **dynamicBg**：新建 `LxScreenBackground` 容器，挂在 `DrawerTabShell` 根层。开启时用 `playback.current?.picUrl` 作模糊封面（对齐 Android `PageContent.tsx:55-76`：cover + blur + `c-content-background` 0.76 遮罩）；关闭或无 pic 时回退主题 bg-image / 现有渐变背景。Bundle 内无主题背景图资源时以渐变兜底，不阻塞功能。
- **fontShadow**：新增 `lxFontShadow()` ViewModifier + Environment key，参数对齐 Android（`c-primary-dark-300-alpha-800`、offset 0.2/0.2、radius 2）；在壳层与主要页面根容器应用，不逐行改所有 Text。

### T6 验证与收尾
- 构建安装 + 模拟器逐屏截图：抽屉头/底部按钮、热门标签、四主题开关效果、键盘场景播放条、长按定位。
- 全量测试回归 + Release IPA；Backlog 追加 Sprint 9 候选。

## 3. 架构与文件

| 文件 | 改动 |
|---|---|
| `LxMusic/Navigation/DrawerMenu.swift` | 品牌头、底部按钮、回调参数 |
| `LxMusic/Navigation/DrawerTabShell.swift` | 回调转发、pager scroll 配置、背景容器 |
| `LxMusic/App/RootView.swift` | suspend 动作、jump 路由状态注入 |
| `LxMusic/Navigation/LxPlayerBar.swift` | 标题格式、长按、键盘隐藏 |
| `LxMusic/Core/Playback/PlaybackController.swift` | `currentListID` 上下文与所有 play 调用点 |
| `LxMusic/Features/Library/MineView.swift`、`Features/Components/OnlineListView.swift` | 定位请求与 ScrollViewReader |
| `LxMusic/Core/OnlineSources/OnlineModels.swift`、`OnlineSourceService.swift` | `OnlineSongListTagInfo` 解析与协议 |
| `LxMusic/Features/SongList/SongListCategoryViewModel.swift`、`SongListTagDrawer.swift` | hotTag 分组与渲染 |
| `LxMusic/DesignSystem/LxThemeManager.swift`、`LxThemeModel.swift`、`Components.swift` | 外观监听、bg-image 暴露、fontShadow modifier |
| `LxMusic/Features/Settings/BasicSettingsGroup.swift` | 四开关 + helpDesc |
| `LxMusicTests/` | 标题格式、tagInfo 解析、主题决策、播放来源上下文单测 |

## 4. 测试策略

- 逻辑层 TDD：`formatMusicName`、hotTag 解析与分组顺序、`themeDecision(autoTheme:colorScheme:)`、播放来源上下文传递、键盘显隐判定，新增约 20+ 用例。
- UI 层：xcodebuild build + 模拟器安装启动 + `simctl io screenshot` 逐屏对照 Android。
- 收尾：全量 447+ 测试通过、IPA 打包、Backlog 更新。

## 5. 风险

- `suspend` selector 为私有 API：仅 TrollStore 自用分发可用；若编译或运行异常，降级为设置页提示「请使用系统手势返回桌面」。
- `TabView` 底层 `UIScrollView` 层级可能随 iOS 版本变化：实施时先在 iOS 18 模拟器验证；失败则改 `UIPageViewController` 包装。
- 长按定位涉及 Tab 切换、列表切换、数据加载、滚动的时序竞争：用一次性 request token + 延迟兜底（对齐 Android 200ms delay）。
- 主题背景图资源未随 bundle 提供：dynamicBg 用封面兜底，hideBgDark 在无图时无可见效果但不报错。
- fontShadow 只在壳层与主要容器生效，非全局逐 Text：记为已知近似，后续 Sprint 可按需扩展。

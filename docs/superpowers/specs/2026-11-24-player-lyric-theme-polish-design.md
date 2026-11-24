# 播放页与歌词页主题化/布局微调设计（2026-11-24）

## 背景与目标

用户提出 4 项微调，采用敏捷方式拆为 3 个 story 交付：

1. `LyricDetailView.swift` 页面背景和字体颜色使用 app 主题设置。
2. `NowPlayingView.swift` 黑胶纹理下移一些。
3. `NowPlayingView.swift` 歌词区域与上下元素间距调到 20。
4. `NowPlayingView.swift` 歌词字幕上下渐隐，高亮行大一个字号。

## 已确认决策（用户选择）

- 黑胶：整张唱片（含外圈和纹理）下移 12pt，不是只移动纹理层。
- 歌词高亮：字号 `+2pt`（约 16pt → 18pt），随用户字号缩放等比生效。
- 渐隐与高亮字号作用于共享 `LyricView`，因此播放页内嵌歌词和全屏歌词页同时生效。
- `LyricDetailView` 保留现有渐变结构，只把色值换成主题 token（不改用 `LxScreenBackground`）。

## Story 1：LyricDetailView 主题化

文件：`LxMusic/Features/Player/LyricDetailView.swift`

- 新增 `@EnvironmentObject private var themeManager: LxThemeManager`（`NowPlayingView` 已在全屏歌词页注入）。
- `background`：
  - 线性渐变色改为 `[c-primary.opacity(0.28), c-main-background, c-app-background]`。
  - 径向光晕改为 `c-primary.opacity(0.35)`。
- `header`：标题 `c-font`，歌名 `c-font-label`，按钮图标 `c-font`，圆形底色 `c-font.opacity(0.08)`。
- `controls`：提示文字 `c-font-label`，偏移文字 `c-primary`，chip 文字 `c-font` / `c-font-label`，chip 底色 `c-font.opacity(...)`，控件区背景 `c-content-background.opacity(0.35)`，顶部细线 `c-border-background`。
- toast：背景 `c-content-background`，描边 `c-border-background`。
- 保留所有布局、字号、交互与 `#Preview` 不变。

## Story 2：NowPlayingView 布局微调

文件：`LxMusic/Features/Player/NowPlayingView.swift`

- `disc(side:)` 增加 `.padding(.top, 12)`，让整张唱片相对 header 下移 12pt。
- `middleStage` 中歌词区上下 `Spacer(minLength:)` 从 `10` / `8` 改为 `20` / `20`。
- `side`、`lyricHeight`、唱片尺寸与阴影、底部控件均不改。

## Story 3：LyricView 渐隐与高亮字号

文件：`LxMusic/Features/Player/LyricView.swift`

- 在 `ScrollView` 上应用上下渐隐 `mask`：`LinearGradient` 色标 `0% clear → 30% black → 70% black → 100% clear`，纵向。
- `lineView` 高亮行字号改为 `fontSize + 2`；非高亮行、翻译行、行内进度条保持原逻辑。
- 不改变自动滚动锚点、点击 seek、拖动暂停 3s 等行为。

## 非目标

- 不引入 `LxScreenBackground` / `LxFontShadow` 到歌词页。
- 不修改 `VinylGrooves` 纹理绘制本身。
- 不新增或修改设置项。

## 测试与验收

- 新增 `LxMusicTests/PlayerLyricStyleTests.swift` 源码断言测试，分别覆盖 3 个 story 的关键改动（主题 token、下移 12pt、间距 20、mask、字号 +2）。
- 每个 story 先写失败断言（红），实现后转绿。
- 运行相关测试与 Release 编译；完整测试中已存在的无关失败不视为本迭代阻塞。
- 人工验收：切换主题后歌词页背景/文字跟随；播放页黑胶位置、歌词间距、上下渐隐与高亮字号符合预期。

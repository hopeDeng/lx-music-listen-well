# 播放页封面贴黑胶视觉设计

**日期：** 2026-11-25

**目标：**
- 把正在播放音乐的封面铺满播放页黑胶唱片的盘面，同时保留明显但不过度的黑胶沟纹质感。
- 采用“全盘封面 + 细纹理”的 A 方向：封面主体清晰，沟纹、暗角和轻微高光只作为质感叠加。
- 只调整播放页视觉层，不改播放器逻辑、封面解析逻辑或数据来源。
- 无封面或加载失败时保留按歌曲 ID 生成的渐变占位，并继续叠加黑胶纹理。

## 背景与现状

- `LxMusic/Features/Player/NowPlayingView.swift:175` 的 `disc(side:)` 已经包含基础分层：
  - 当前歌曲 `currentSong = playback.current ?? player.current`。
  - 有 `picUrl` 时用 `AsyncImage` 加载，并通过 `scaledToFill()` 铺满圆盘。
  - 无 URL 或加载失败时使用 `LxTheme.placeholderGradient(for:)`。
  - `VinylGrooves()` 在封面之上绘制黑色同心沟纹。
  - 径向渐变用于压暗盘面外圈。
  - 中心圆形标签显示音符。
  - 阴影值为用户手改：`.shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 0)`。
- `VinylGrooves` 当前在 `NowPlayingView.swift:384` 使用 `Canvas` 绘制：半径每 4pt 一圈、线宽 0.6、黑色 12% 透明度。
- 旋转由 `angle` 驱动，每 0.05 秒增加 0.3 度；切歌时 `angle` 归零。
- 当前问题不是缺少封面链路，而是黑胶质感偏弱、封面与纹理的主次关系不够明确。

## 已确认决策

- 视觉方向：A，全盘封面 + 细纹理。
- 纹理强度：保留现有细密黑沟纹，再增加极淡反射线和柔和高光；不采用强纹理或中心标签方案。
- 改动范围：只改 `NowPlayingView.swift` 的黑胶视觉层与相关守卫测试。
- 不在播放页接入 `OnlineCoverResolver`，不改变播放页的封面 URL 获取方式。
- 加载中、失败、无 URL 都沿用现有渐变占位，不弹错误、不新增网络请求。
- 保留用户手改：
  - `LxMusic/Features/Player/NowPlayingView.swift` 中黑胶阴影 `.shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 0)`。
  - `LxMusic/Resources/lang/en-us.json` 的 `app_name: "Listen Well"`、`app_name_suffix: "LX"`。
  - `LxMusic/Resources/lang/zh-cn.json` 的 `app_name: "动听音悦"`、`app_name_suffix: "洛雪"`。
  - `LxMusic/Resources/lang/zh-tw.json` 的 `app_name: "動聽音悅"`、`app_name_suffix: "洛雪"`。
- 不执行 `git add` / `git commit`。
- 本轮不安排睡眠；如用户另行要求再处理。

## 架构与组件设计

### 分层结构

- `disc(side:)` 继续保持两层 `ZStack`：
  - 外层：静态描边圆环和旋转唱片内容。
  - 内层：随 `angle` 旋转的完整唱片内容。
- 内层自下而上保持以下顺序：
  1. 封面层：`AsyncImage` 成功时 `image.resizable().scaledToFill()`；失败或无 URL 时为 `LxTheme.placeholderGradient(for:)`。
  2. 沟纹层：`VinylGrooves()`。
  3. 高光层：左上方向的柔和渐变高光，使用极淡透明度和系统混合能力。
  4. 暗角层：`RadialGradient` 将外圈逐渐压暗，使封面融入唱片边缘。
  5. 中心标签：保持 `side * 0.34` 尺寸和音符图标。
- `.frame(width: side, height: side)`、`.clipShape(Circle())`、用户手改阴影和 `.rotationEffect(.degrees(angle))` 保持在现有位置。

### 纹理参数

- `VinylGrooves` 继续使用 `Canvas`，保留：
  - 半径从 4 开始，每次增加 4。
  - `Path(ellipseIn:)` 绘制同心圆。
  - 黑线宽度 0.6。
  - 黑色透明度 0.12。
- 在同一 `Canvas` 中增加一轮极淡反射线：
  - 与黑沟纹错位半格，形成沟槽边缘的反光。
  - 白色透明度控制在 0.03–0.04。
  - 线宽不超过 0.5。
  - 不新增第二轮全盘扫描半径，避免性能明显下降。
- 高光层：
  - 使用 `LinearGradient` 从左上白色低透明度过渡到透明。
  - 透明度约 0.08–0.10。
  - 只作为轻微反射，不改变封面主色。
- 暗角层：
  - 保留 `RadialGradient`，中心透明、外圈黑色。
  - 外圈黑色透明度维持约 0.4，不进一步压暗封面。

### 状态与切歌

- 不新增 `@State`、`@Binding`、`Task` 或环境依赖。
- 不新增封面解析器调用；仍直接使用 `currentSong?.picUrl`。
- 切歌时继续由现有 `.onChange(of: player.current?.id)` 把 `angle` 归零。
- `AsyncImage` 的 URL 变化时继续由 SwiftUI 重建 phase；本设计不额外引入缓存层。

## 文件范围

- 修改：`LxMusic/Features/Player/NowPlayingView.swift`
- 修改或新增守卫测试：`LxMusicTests/PlayerLyricStyleTests.swift`
- 不修改：`LxMusic/DesignSystem/Components.swift`
- 不修改：`LxMusic/Core/OnlineSources/**`
- 不修改：`LxMusic/Resources/music-sdk.js`、`Vendor/music-sdk/**`、`Tools/music-sdk/**`
- 不修改语言文件中的用户手改应用名。

## 测试策略

- 采用 TDD：先写失败测试，确认 RED，再实现，最后 GREEN 与全量验证。
- 在 `PlayerLyricStyleTests.swift` 增加源码守卫：
  - `disc(side:)` 中仍使用 `AsyncImage` 和 `.scaledToFill()`。
  - `VinylGrooves()` 仍在封面层之后、暗角层之前。
  - `VinylGrooves` 仍使用 `Canvas` 绘制同心沟纹，并包含反射线相关实现。
  - 用户手改阴影字符串完全保留。
  - `NowPlayingView.swift` 不出现 `onlineCoverResolver` 或 `getPic`，确保本轮没有扩大数据来源范围。
- 现有布局守卫继续保留：
  - `.padding(.top, 12)`
  - `Spacer(minLength: 10)`
  - `discOccupiedHeight = side + 32 + 12`
  - `lyricHeight = max(60, geometry.size.height - discOccupiedHeight - 20)`
- 全量测试应通过；若测试数量变化，以实际总数为准，要求 0 failures。

## 验证与交付

- 目标测试 RED → GREEN。
- 全量 `xcodebuild test` 通过。
- simulator build 通过。
- 在模拟器中检查：
  - 有封面歌曲：封面铺满唱片，细沟纹可见但不遮挡主体。
  - 无封面或加载失败歌曲：渐变占位仍叠加纹理。
  - 切歌：封面和角度重置正常。
  - 播放/暂停：旋转与中心标签行为不变。
  - 阴影和布局：与用户手改一致。
- 按 README 流程重建未签名 arm64 IPA：`DongTingYinYue-unsigned.ipa`。
- `unzip -tq` 校验 IPA。
- 核对用户手改仍保留。
- 不执行 `git add` / `git commit`。

# 黑胶封面内缩与中心层隐藏设计

**日期：** 2026-11-26

**目标：**
- 播放页黑胶唱片成功加载真实封面后，不再显示中间的黑色圆和音符图标。
- 封面铺满唱片时保持圆形并作为同心圆相对唱片半径内缩 5pt，边缘露出当前按歌曲 ID 生成的渐变唱片底色。
- 加载中、加载失败、无封面 URL 时保持原占位与中心层行为。

## 背景与现状

- `LxMusic/Features/Player/NowPlayingView.swift:175` 的 `disc(side:)` 当前在封面 URL 有效时直接用 `AsyncImage` 铺底：`.success` 使用 `image.resizable().scaledToFill()`，其他 phase 使用 `LxTheme.placeholderGradient(for: song.id)`。
- 沟纹、高光、暗角和中心黑圆/音符目前都在同一个 `ZStack` 中，中心层无条件显示。
- 用户手改阴影 `.shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 0)` 必须保留。
- 现有守卫测试在 `LxMusicTests/PlayerLyricStyleTests.swift` 中锁定层级顺序、纹理参数、占位渐变和用户手改。

## 已确认决策

- “有封面”以 `AsyncImage` 的 `.success(let image)` 为准，不以歌曲是否带 `picUrl` 为准。
- 成功加载真实封面时隐藏中心黑圆和音符图标。
- 加载中、失败、无 URL 时继续显示中心黑圆和音符，并沿用 `LxTheme.placeholderGradient(for:)`。
- 封面层固定内缩 5pt，不按屏幕或唱片尺寸比例变化；封面本身仍为圆形，是半径比唱片小 5pt 的同心圆。
- 内缩后边缘露出当前随机底色，即沿用 `LxTheme.placeholderGradient(for: song.id)` 生成的按歌曲 ID 渐变。
- 采用按 `AsyncImage phase` 重排的方案，不新增 `@State`、不使用自定义图片加载器。
- 不执行 `git add` / `git commit`。

## 方案选择

### 采用：按 AsyncImage phase 重排

- 抽出 `vinylLayers(side:showCenterLabel:)`，统一承载沟纹、高光、暗角和可选中心层。
- `AsyncImage` 的 `.success` 分支只叠加内缩封面并传 `showCenterLabel: false`。
- 加载中、失败、无 URL 分支传 `showCenterLabel: true`。
- 优点是中心层显示与否完全由当前 phase 决定，切歌和失败都不会残留状态。

### 不采用：新增 @State coverLoaded

- 改动看似更小，但需要在 phase 与 `onChange` 中同步布尔值。
- 快速切歌、加载失败或 phase 回退时容易残留错误的中心层状态。

### 不采用：自定义图片加载器

- 可控性最高，但要新增下载、缓存和状态管理。
- 超出这次视觉调整范围，不值得引入。

## 架构与组件设计

### disc(side:)

- 保留外层 `ZStack`、描边圆环、`.frame(width: side + 32, height: side + 32)`、`.padding(.top, 12)`。
- 内层仍固定 `.frame(width: side, height: side)`、`.clipShape(Circle())`、用户手改阴影和 `.rotationEffect(.degrees(angle))`。
- 有效封面 URL 分支：
  - `AsyncImage(url: parsed)` 内先铺 `LxTheme.placeholderGradient(for: song.id)` 作为唱片底色。
  - `.success(let image)` 时叠加 `image.resizable().scaledToFill().frame(width: side - 10, height: side - 10).clipShape(Circle())`，形成半径比唱片小 5pt 的同心圆封面。
  - 调用 `vinylLayers(side: side, showCenterLabel: false)`。
  - 非 `.success` 时不叠加图片，只显示底色，并调用 `vinylLayers(side: side, showCenterLabel: true)`。
- 无有效 URL 分支：
  - 显示 `LxTheme.placeholderGradient(for: currentSong?.id ?? "")`。
  - 调用 `vinylLayers(side: side, showCenterLabel: true)`。

### vinylLayers(side:showCenterLabel:)

- 使用 `@ViewBuilder` 返回叠加层，顺序保持：
  1. `VinylGrooves()`
  2. 柔和高光 `LinearGradient` + `.blendMode(.screen)`
  3. 暗角 `RadialGradient`
  4. 条件显示的中心黑圆与 `Image(systemName: "music.note")`
- 中心层必须由 `if showCenterLabel` 包裹；尺寸仍为 `side * 0.34`，音符字号仍为 `side * 0.1`，颜色与描边保持不变。
- 高光、暗角和 `VinylGrooves` 参数不改；封面内缩只作用于图片层，不改变沟纹与暗角尺寸；封面层在自身 `frame` 后 `clipShape(Circle())`，保持圆形而非方形贴边。

## 文件范围

- 修改：`LxMusic/Features/Player/NowPlayingView.swift`
- 修改：`LxMusicTests/PlayerLyricStyleTests.swift`
- 不修改：`LxMusic/Core/**`
- 不修改：`LxMusic/Resources/lang/*.json` 中用户手改应用名
- 不修改：`VinylGrooves` 的参数与绘制方式
- 不执行 `git add` / `git commit`

## 测试策略

- 更新 `PlayerLyricStyleTests.swift` 源码守卫：
  - `disc(side:)` 中仍包含 `AsyncImage(url: parsed)` 与 `image.resizable().scaledToFill()`。
  - 成功分支包含 `.frame(width: side - 10, height: side - 10).clipShape(Circle())`，且封面图片层保持同心圆。
  - 存在 `vinylLayers(side:showCenterLabel:)` helper。
  - `Image(systemName: "music.note")` 位于 `if showCenterLabel` 块内。
  - `LxTheme.placeholderGradient(for: song.id)` 作为成功加载时的底层仍保留。
  - 无 URL 分支的 `LxTheme.placeholderGradient(for: currentSong?.id ?? "")` 仍保留。
  - 沟纹、高光、暗角、中心层的顺序不变。
  - 用户手改阴影字符串完全保留。
- 不新增运行时状态测试；视觉行为由源码守卫和真机验收确认。
- 全量测试应通过；若测试数量变化，以实际总数为准，要求 0 failures。

## 验证与交付

- 全量 `xcodebuild test` 通过。
- 按 README 流程重建未签名 arm64 IPA：`DongTingYinYue-unsigned.ipa`。
- `unzip -tq` 校验 IPA。
- 核对用户手改仍保留。
- 真机或模拟器验收：
  - 封面成功加载：中心黑圆和音符消失，封面是半径比唱片小 5pt 的同心圆，外边缘保持 5pt 渐变底色细边。
  - 封面加载中或失败：显示占位渐变与中心层。
  - 无封面 URL：显示占位渐变与中心层。
  - 切歌：封面、中心层和旋转状态无残留。
  - 阴影、布局、歌词区域不受影响。
- 不执行 `git add` / `git commit`。

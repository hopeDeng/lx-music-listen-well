# SwiftUI 预览 Canvas 支持 —— 设计文档

日期：2026-11-23
状态：已批准，进入实施
前置：Xcode Canvas 无法显示预览；根因为工程内 116 个 Swift 文件均无 `#Preview` / `PreviewProvider`，且 `project.yml` / `project.pbxproj` 未显式设置 `ENABLE_PREVIEWS`。对照组 listen-well 模板自带 `#Preview` 且 `ENABLE_PREVIEWS = YES`。

## 1. 目标

让 LxMusic 工程在 Xcode Canvas 中能稳定渲染 SwiftUI 预览，且预览不触碰真实用户数据、网络与 JS SDK。

1. 构建配置显式开启预览。
2. 提供一个无副作用的预览专用依赖容器，让所有 View 的依赖可注入。
3. 给核心页面与轻量组件添加 `#Preview`。

不做：生产依赖装配行为变更（现有 `init()` 语义保持）、网络请求真实发起、UIApplication / AVAudioSession 系统能力调用、新增第三方依赖。

## 2. 用户裁定（澄清记录）

- 选择方案 C（完整 DI 改造）：给 `AppContainer` 增加预览专用注入构造器，预览无副作用且测试可复用。
- 预览页面范围：`MineView`、`SearchView`、`SongListCategoryView`、`NowPlayingView`、`SearchBlankView`。

## 3. 架构与组件

### 3.1 构建配置

`project.yml` 的 `settings.base` 增加：

```yaml
ENABLE_PREVIEWS: YES
```

运行 `xcodegen generate` 写回 `LxMusic.xcodeproj/project.pbxproj`，确认 Debug/Release 配置均含 `ENABLE_PREVIEWS = YES`。

### 3.2 AppContainer 预览构造器

文件：`LxMusic/App/AppContainer.swift`

- 保留现有 `init()` 作为生产入口，行为完全不变。
- 新增 `init(preview:)`：所有存储依赖使用隔离资源构造。
  - `UserDefaults(suiteName: "preview.<UUID>")`
  - `FileManager.default.temporaryDirectory.appendingPathComponent("lx-preview-<UUID>")`
  - `scriptStore: ScriptStore(directory: temp, defaults: isolatedDefaults)`
  - `httpClient: HTTPClient(session: URLSession(configuration: .ephemeral))`
  - `sourceManager: ScriptSourceManager(..., preloadScript: "", bundledScript: nil, defaults: isolatedDefaults)`
  - `onlineService: OnlineSourceService(runtime: UnavailableMusicSDK(), cache: OnlineSourceCache(ttl: 60))`
  - `lyricService: LyricService(providers: [sourceManager])`
  - `library / favorites / localMusic`: 各自 `init(directory: temp)`
  - `appearance: AppearanceSettings(defaults: isolatedDefaults)`
  - `settings: LxSettings(defaults: isolatedDefaults)`
  - `i18n: LxI18n(langId: "zh-cn")`
  - `themeManager: LxThemeManager(settings: settings)`
  - `player: PlayerEngine()`（仅创建 AVPlayer，不播放）
  - `sleepTimer: SleepTimer()`
- 为避免两套装配逻辑漂移，将共享装配抽取为私有 `static func assemble(...)`，生产 `init()` 与预览 `init(preview:)` 都调用它。
- 预览构造器不抛错：临时目录创建失败时静默降级，各 store 以空数据启动。

### 3.3 预览支撑层

新增 `LxMusic/App/PreviewSupport.swift`（仅在 `#Preview` 中引用，不参与生产逻辑）：

- `enum PreviewContainer`：提供 `static func make() -> AppContainer`，返回 `AppContainer(preview:)`，并可选写入示例歌曲数据。
- `struct PreviewEnvironment: ViewModifier`：统一注入以下环境对象与环境变量：
  - `library`、`favorites`、`localMusic`、`downloads`、`appearance`、`sleepTimer`、`dislike`、`settings`、`i18n`、`themeManager`、`versionModel`
  - `.environment(\.onlineSourceService, container.onlineService)`
- `extension View` 提供 `.previewEnvironment(_:)` 便捷方法。

### 3.4 预览声明

在以下文件末尾追加 `#Preview`（`swift` 文件）：

| 文件 | 预览内容 |
| --- | --- |
| `Features/Library/MineView.swift` | `MineView(container: container, playback: container.playback).previewEnvironment(container)` |
| `Features/Search/SearchView.swift` | `SearchView(viewModel: ..., playback: ..., songListService: ...)`，service 使用轻量 fake（返回空结果），`.previewEnvironment(container)` |
| `Features/SongList/SongListCategoryView.swift` | `SongListCategoryView(service: fake, source: "wy", playback: ...)`, `.previewEnvironment(container)` |
| `Features/Player/NowPlayingView.swift` | `NowPlayingView(playback: player: sourceManager:)`，`.previewEnvironment(container)` |
| `Features/Search/SearchBlankView.swift` | 独立 suite 的 settings / themeManager / i18n，示例热搜与历史数据 |

在线服务 fake 直接在 `PreviewSupport.swift` 内实现 `OnlineSearching` / `OnlineSongListProviding` 协议，返回固定示例数据，不访问网络。

## 4. 数据流

```
#Preview 闭包
  → PreviewContainer.make()
  → AppContainer(preview:) → 隔离 UserDefaults + 临时目录
  → 各 Store / Manager / Service
  → View 的 @ObservedObject / @EnvironmentObject
  → Canvas 渲染
```

网络层：`UnavailableMusicSDK` 直接抛错，fake service 返回固定数据；不发起真实请求。

## 5. 错误处理

- 预览构造器不抛错，任何资源缺失均降级为空数据或默认值。
- 单个 View 的预览若运行时崩溃，可独立移除该 `#Preview`，不影响其他预览与生产构建。
- `#Preview` 代码不参与 Release 归档产物逻辑（Xcode 预览编译产物不进入 App 包）。

## 6. 测试策略

- 源码级测试：新增 `LxMusicTests/PreviewSupportTests.swift`，断言：
  - `project.yml` 含 `ENABLE_PREVIEWS: YES`
  - `AppContainer.swift` 含 `init(preview:)`
  - 五个目标 View 文件均含 `#Preview`
  - `PreviewSupport.swift` 存在且含 `PreviewEnvironment`
  - 预览装配不引用 `UserDefaults.standard`、不调用真实网络
- 全量单元测试：`xcodebuild test` Debug 配置，全部通过、0 失败。
- 构建验证：`xcodegen generate` 后 `pbxproj` 含 `ENABLE_PREVIEWS = YES`；Debug 构建零错误。
- 人工验证：在 Xcode 打开上述 View 文件，Canvas 能渲染；需用户确认（CLI 无 GUI）。

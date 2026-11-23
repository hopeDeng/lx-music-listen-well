# SwiftUI 预览 Canvas 支持 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让 LxMusic 工程在 Xcode Canvas 中稳定渲染 SwiftUI 预览，预览不触碰真实用户数据、网络与 JS SDK。

**Architecture:** 显式开启 `ENABLE_PREVIEWS` 并重新生成工程；给 `AppContainer` 增加隔离依赖的 `init(preview:)`，生产 `init()` 行为不变；新增 `PreviewSupport.swift` 提供 fake service 与统一环境注入；给 5 个核心 View 追加 `#Preview`。

**Tech Stack:** Swift 5.9 / SwiftUI / XcodeGen / xcodebuild / XCTest（源码级断言）

---

### Task 1: 开启 ENABLE_PREVIEWS

**Files:**
- Modify: `project.yml:8-16`
- Modify: `LxMusic.xcodeproj/project.pbxproj`（由 xcodegen 生成，不手改）
- Test: `LxMusicTests/PreviewSupportTests.swift`（新建）

- [ ] **Step 1: 写失败测试**

创建 `LxMusicTests/PreviewSupportTests.swift`，内容先只包含：

```swift
import XCTest

final class PreviewSupportTests: XCTestCase {
  func testProjectEnablesPreviews() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()          // LxMusicTests
      .deletingLastPathComponent()          // repo root
    let yml = try String(contentsOf: root.appendingPathComponent("project.yml"), encoding: .utf8)
    XCTAssertTrue(yml.contains("ENABLE_PREVIEWS: YES"))
  }
}
```

- [ ] **Step 2: 运行确认失败**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/PreviewSupportTests`
Expected: FAIL（断言 `ENABLE_PREVIEWS: YES` 不存在）

- [ ] **Step 3: 修改 project.yml**

在 `settings.base` 中 `ALWAYS_SEARCH_USER_PATHS: NO` 之后插入一行：

```yaml
    ENABLE_PREVIEWS: YES
```

- [ ] **Step 4: 重新生成工程**

Run: `xcodegen generate`
Expected: 输出含 `Project 'LxMusic' generated.`；随后验证：

Run: `grep -n "ENABLE_PREVIEWS" LxMusic.xcodeproj/project.pbxproj`
Expected: Debug 与 Release 配置各有一行 `ENABLE_PREVIEWS = YES;`

- [ ] **Step 5: 运行确认通过**

Run: 同 Step 2 的命令
Expected: PASS

---

### Task 2: AppContainer 预览构造器

**Files:**
- Modify: `LxMusic/App/AppContainer.swift:4-46`

- [ ] **Step 1: 追加失败测试**

在 `PreviewSupportTests.swift` 追加：

```swift
  func testAppContainerHasPreviewInitializer() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
    let source = try String(
      contentsOf: root.appendingPathComponent("LxMusic/App/AppContainer.swift"),
      encoding: .utf8
    )
    XCTAssertTrue(source.contains("init(preview:"))
    XCTAssertTrue(source.contains("UnavailableMusicSDK()"))
  }
```

- [ ] **Step 2: 运行确认失败**

Run: `xcodebuild test ... -only-testing:LxMusicTests/PreviewSupportTests`
Expected: FAIL

- [ ] **Step 3: 实现**

将 `AppContainer.swift` 中的属性声明从带默认值的 `let` 改为无默认值的 `let`，并新增生产 `init()` 与预览 `init(preview:)`。完整替换文件前 46 行为以下代码（后续 `lazy var` 及方法保持不变）：

```swift
import Foundation

@MainActor
final class AppContainer: ObservableObject {
  let scriptStore: ScriptStore
  let player: PlayerEngine
  let httpClient: HTTPClient
  let sourceManager: ScriptSourceManager
  let onlineService: OnlineSourceService
  let lyricService: LyricService
  let library: UserLibraryStore
  let favorites: FavoriteSongListStore
  let localMusic: LocalMusicStore
  let appearance: AppearanceSettings
  let sleepTimer: SleepTimer
  let settings: LxSettings
  let i18n: LxI18n
  let themeManager: LxThemeManager

  init() {
    let settings = LxSettings()
    let scriptStore = ScriptStore()
    let httpClient = HTTPClient()
    let player = PlayerEngine()
    let library = UserLibraryStore()
    let favorites = FavoriteSongListStore()
    let localMusic = LocalMusicStore()
    let appearance = AppearanceSettings()
    let sleepTimer = SleepTimer()
    let i18n = LxI18n(langId: settings.string("common.langId"))
    let themeManager = LxThemeManager(settings: settings)

    let sourceManager = ScriptSourceManager(
      scriptStore: scriptStore,
      httpClient: httpClient,
      preloadScript: Self.loadPreloadScript(),
      bundledScript: Self.loadBundledDefaultScript()
    )

    let runtime: MusicSDKCalling
    if let created = try? MusicSDKRuntime(http: httpClient) {
      runtime = created
    } else {
      runtime = UnavailableMusicSDK()
    }
    let onlineService = OnlineSourceService(
      runtime: runtime,
      cache: OnlineSourceCache()
    )
    let lyricService = LyricService(providers: [
      sourceManager,
      BuiltInLyricProvider(sdk: runtime),
    ])

    self.settings = settings
    self.scriptStore = scriptStore
    self.httpClient = httpClient
    self.player = player
    self.library = library
    self.favorites = favorites
    self.localMusic = localMusic
    self.appearance = appearance
    self.sleepTimer = sleepTimer
    self.i18n = i18n
    self.themeManager = themeManager
    self.sourceManager = sourceManager
    self.onlineService = onlineService
    self.lyricService = lyricService
  }

  /// 预览/测试专用构造器：所有持久化与网络依赖均隔离，不触碰 .standard、
  /// Application Support、真实 JS SDK 或真实网络。
  init(preview: Void = ()) {
    let suite = "preview.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite) ?? UserDefaults.standard
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("lx-preview-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let settings = LxSettings(defaults: defaults)
    let scriptStore = ScriptStore(directory: directory, defaults: defaults)
    let httpClient = HTTPClient(session: URLSession(configuration: .ephemeral))
    let player = PlayerEngine()
    let library = UserLibraryStore(directory: directory)
    let favorites = FavoriteSongListStore(directory: directory)
    let localMusic = LocalMusicStore(directory: directory)
    let appearance = AppearanceSettings(defaults: defaults)
    let sleepTimer = SleepTimer()
    let i18n = LxI18n(langId: "zh-cn")
    let themeManager = LxThemeManager(settings: settings)

    let sourceManager = ScriptSourceManager(
      scriptStore: scriptStore,
      httpClient: httpClient,
      preloadScript: "",
      bundledScript: nil,
      defaults: defaults
    )
    let runtime = UnavailableMusicSDK()
    let onlineService = OnlineSourceService(
      runtime: runtime,
      cache: OnlineSourceCache(ttl: 60)
    )
    let lyricService = LyricService(providers: [sourceManager])

    self.settings = settings
    self.scriptStore = scriptStore
    self.httpClient = httpClient
    self.player = player
    self.library = library
    self.favorites = favorites
    self.localMusic = localMusic
    self.appearance = appearance
    self.sleepTimer = sleepTimer
    self.i18n = i18n
    self.themeManager = themeManager
    self.sourceManager = sourceManager
    self.onlineService = onlineService
    self.lyricService = lyricService
  }
```

注意：`init(preview: Void = ())` 通过参数标签 `preview:` 与 `init()` 区分；调用点写成 `AppContainer(preview: ())`。

- [ ] **Step 4: 运行确认通过**

Run: 同 Task 1 的测试命令
Expected: PASS

---

### Task 3: PreviewSupport.swift

**Files:**
- Create: `LxMusic/App/PreviewSupport.swift`
- Test: `LxMusicTests/PreviewSupportTests.swift`

- [ ] **Step 1: 追加失败测试**

```swift
  func testPreviewSupportExists() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
    let path = root.appendingPathComponent("LxMusic/App/PreviewSupport.swift")
    XCTAssertTrue(FileManager.default.fileExists(atPath: path.path))
    let source = try String(contentsOf: path, encoding: .utf8)
    XCTAssertTrue(source.contains("struct PreviewEnvironment"))
    XCTAssertTrue(source.contains("PreviewFakeSearchService"))
    XCTAssertFalse(source.contains("UserDefaults.standard"))
  }
```

- [ ] **Step 2: 运行确认失败**

Expected: FAIL（文件不存在）

- [ ] **Step 3: 创建 PreviewSupport.swift**

```swift
import SwiftUI

// MARK: - 预览容器工厂

enum PreviewContainer {
  @MainActor
  static func make() -> AppContainer {
    let container = AppContainer(preview: ())
    seedSampleSongs(into: container)
    return container
  }

  @MainActor
  private static func seedSampleSongs(into container: AppContainer) {
    let samples = [
      MusicInfo(id: "p1", name: "晴天", singer: "周杰伦", source: "wy",
                interval: "04:29", albumName: "叶惠美"),
      MusicInfo(id: "p2", name: "海阔天空", singer: "Beyond", source: "wy",
                interval: "05:26", albumName: "乐与怒"),
      MusicInfo(id: "p3", name: "稻香", singer: "周杰伦", source: "wy",
                interval: "03:43", albumName: "魔杰座"),
    ]
    for song in samples { container.library.add(song, to: UserLibraryStore.defaultID) }
  }
}

// MARK: - 预览用在线服务 fake（返回固定数据，不访问网络）

private func previewSong(_ id: String, _ name: String, _ singer: String) -> OnlineSong {
  OnlineSong(
    raw: [
      "songmid": .string(id),
      "name": .string(name),
      "singer": .string(singer),
      "source": .string("wy"),
      "interval": .string("04:00"),
    ],
    fallbackSource: "wy"
  )
}

private func previewList(_ id: String, _ name: String) -> OnlineSongList {
  OnlineSongList(
    raw: ["id": .string(id), "name": .string(name), "source": .string("wy"),
          "playCount": .string("12.3万")],
    fallbackSource: "wy"
  )
}

struct PreviewFakeSearchService: OnlineSearching {
  func search(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSearchResult {
    OnlineSearchResult(
      list: [previewSong("s1", "晴天", "周杰伦"), previewSong("s2", "稻香", "周杰伦")],
      allPage: 1, total: 2, limit: limit, source: source
    )
  }
  func tipSearch(keyword: String) async throws -> [String] { ["晴天", "稻香"] }
  func hotSearch(source: String) async throws -> [String] { ["晴天", "海阔天空", "稻香"] }
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    OnlineSongListResult(
      list: [previewList("l1", "华语经典"), previewList("l2", "深夜单曲")],
      allPage: 1, total: 2, limit: limit, source: source
    )
  }
}

struct PreviewFakeSongListService: OnlineSongListProviding {
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    OnlineSongListResult(
      list: [previewList("l1", "华语经典"), previewList("l2", "深夜单曲")],
      allPage: 1, total: 2, limit: limit, source: source
    )
  }
  func songListTags(source: String) async throws -> OnlineSongListTagInfo {
    OnlineSongListTagInfo(tags: [], hotTag: [])
  }
  func songListByTag(
    source: String, sortId: String, tagId: String, page: Int, limit: Int
  ) async throws -> OnlineSongListResult {
    OnlineSongListResult(list: [], allPage: 1, total: 0, limit: limit, source: source)
  }
  func songListDetail(source: String, id: String, page: Int, limit: Int) async throws -> OnlineSongListDetail {
    OnlineSongListDetail(
      list: [previewSong("s1", "晴天", "周杰伦")],
      allPage: 1, total: 1, limit: limit, source: source, info: nil
    )
  }
}

// MARK: - 统一环境注入

struct PreviewEnvironment: ViewModifier {
  let container: AppContainer

  func body(content: Content) -> some View {
    content
      .environmentObject(container.library)
      .environmentObject(container.favorites)
      .environmentObject(container.localMusic)
      .environmentObject(container.downloads)
      .environmentObject(container.appearance)
      .environmentObject(container.sleepTimer)
      .environmentObject(container.dislike)
      .environmentObject(container.settings)
      .environmentObject(container.i18n)
      .environmentObject(container.themeManager)
      .environmentObject(container.versionModel)
      .environment(\.onlineSourceService, container.onlineService)
  }
}

extension View {
  func previewEnvironment(_ container: AppContainer) -> some View {
    modifier(PreviewEnvironment(container: container))
  }
}
```

- [ ] **Step 4: 运行确认通过**

Run: 同 Task 1 的测试命令
Expected: PASS

---

### Task 4: 给 5 个 View 添加 #Preview

**Files:**
- Modify: `LxMusic/Features/Library/MineView.swift`（末尾追加）
- Modify: `LxMusic/Features/Search/SearchView.swift`（末尾追加）
- Modify: `LxMusic/Features/SongList/SongListCategoryView.swift`（末尾追加）
- Modify: `LxMusic/Features/Player/NowPlayingView.swift`（末尾追加）
- Modify: `LxMusic/Features/Search/SearchBlankView.swift`（末尾追加）
- Test: `LxMusicTests/PreviewSupportTests.swift`

- [ ] **Step 1: 追加失败测试**

```swift
  func testCoreViewsHavePreviews() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
    let files = [
      "LxMusic/Features/Library/MineView.swift",
      "LxMusic/Features/Search/SearchView.swift",
      "LxMusic/Features/SongList/SongListCategoryView.swift",
      "LxMusic/Features/Player/NowPlayingView.swift",
      "LxMusic/Features/Search/SearchBlankView.swift",
    ]
    for file in files {
      let source = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
      XCTAssertTrue(source.contains("#Preview"), "\(file) 缺少 #Preview")
    }
  }
```

- [ ] **Step 2: 运行确认失败**

Expected: FAIL

- [ ] **Step 3: 追加预览代码**

在 `MineView.swift` 末尾追加：

```swift
#Preview {
  let container = PreviewContainer.make()
  return MineView(container: container, playback: container.playback)
    .previewEnvironment(container)
}
```

在 `SearchView.swift` 末尾追加：

```swift
#Preview {
  let container = PreviewContainer.make()
  let viewModel = SearchViewModel(service: PreviewFakeSearchService())
  return SearchView(
    viewModel: viewModel,
    playback: container.playback,
    songListService: PreviewFakeSongListService()
  )
  .previewEnvironment(container)
}
```

在 `SongListCategoryView.swift` 末尾追加：

```swift
#Preview {
  let container = PreviewContainer.make()
  return SongListCategoryView(
    service: PreviewFakeSongListService(),
    source: "wy",
    playback: container.playback
  )
  .previewEnvironment(container)
}
```

在 `NowPlayingView.swift` 末尾追加：

```swift
#Preview {
  let container = PreviewContainer.make()
  return NowPlayingView(
    playback: container.playback,
    player: container.player,
    sourceManager: container.sourceManager
  )
  .previewEnvironment(container)
}
```

在 `SearchBlankView.swift` 末尾追加：

```swift
#Preview {
  let defaults = UserDefaults(suiteName: "preview.blank.\(UUID().uuidString)") ?? .standard
  return SearchBlankView(
    hotKeywords: ["晴天", "稻香", "海阔天空"],
    history: ["周杰伦", "Beyond"],
    onSearch: { _ in },
    onClearHistory: {},
    onRemoveHistory: { _ in }
  )
  .environmentObject(LxSettings(defaults: defaults))
  .environmentObject(LxThemeManager(settings: LxSettings(defaults: defaults)))
  .environmentObject(LxI18n(langId: "zh-cn"))
}
```

注意：`SearchBlankView` 预览里创建两个 `LxSettings` 实例会导致 themeManager 与 view 的 settings 不是同一个对象；改为只创建一个：

```swift
#Preview {
  let settings = LxSettings(defaults: UserDefaults(suiteName: "preview.blank.\(UUID().uuidString)") ?? .standard)
  return SearchBlankView(
    hotKeywords: ["晴天", "稻香", "海阔天空"],
    history: ["周杰伦", "Beyond"],
    onSearch: { _ in },
    onClearHistory: {},
    onRemoveHistory: { _ in }
  )
  .environmentObject(settings)
  .environmentObject(LxThemeManager(settings: settings))
  .environmentObject(LxI18n(langId: "zh-cn"))
}
```

- [ ] **Step 4: 运行确认通过**

Run: 同 Task 1 的测试命令
Expected: PASS

---

### Task 5: 全量构建与测试验证

**Files:** 无

- [ ] **Step 1: Debug 构建**

Run: `xcodebuild build -project LxMusic.xcodeproj -scheme LxMusic -configuration Debug -destination 'generic/platform=iOS Simulator'`
Expected: `** BUILD SUCCEEDED **`，0 error

- [ ] **Step 2: 全量测试**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 16'`
Expected: 全部测试通过，0 失败（基线 476+）

- [ ] **Step 3: 确认 pbxproj 配置**

Run: `grep -n "ENABLE_PREVIEWS" LxMusic.xcodeproj/project.pbxproj`
Expected: Debug 与 Release 各一处 `YES`

- [ ] **Step 4: 人工 Canvas 验证（交由用户）**

在 Xcode 打开上述 5 个 View 文件，确认 Canvas 渲染；确认 scheme 的 Run 配置为 Debug（Release 下 Xcode 会因 `-O` 禁用预览）。

---

## Self-Review

- Spec coverage：配置开启（T1）、预览构造器（T2）、PreviewSupport 与 fake（T3）、5 个预览（T4）、验证（T5）全部覆盖。
- Placeholder：无 TBD / TODO。
- Type consistency：`init(preview:)`、`PreviewContainer.make()`、`previewEnvironment(_:)`、`PreviewFakeSearchService`、`PreviewFakeSongListService` 在 T2–T4 中命名一致。

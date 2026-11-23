# 全量 SwiftUI 预览覆盖 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 给 LxMusic 工程内全部 87 个 SwiftUI View / ViewModifier 结构体添加 `#Preview`（已有 5 个，新增 82 个）。

**Architecture:** 扩展 `PreviewSupport.swift` 提供示例数据、fake service 与快捷工厂；按目录分批，每个 View 在所属文件末尾追加独立 `#Preview`；private 组件同文件直接构造，ViewModifier 用示例 View 应用 modifier；最后源码级测试 + 构建验证覆盖率。

**Tech Stack:** Swift 5.9 / SwiftUI / XcodeGen / xcodebuild / XCTest（源码级断言）

---

### Task 1: 扩展 PreviewSupport

**Files:** Modify `LxMusic/App/PreviewSupport.swift`; Test `LxMusicTests/PreviewCoverageTests.swift`

- [ ] **Step 1: 写失败测试**

创建 `LxMusicTests/PreviewCoverageTests.swift`：

```swift
import XCTest

final class PreviewCoverageTests: XCTestCase {
  func testPreviewSupportProvidesSampleFactories() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
    let source = try String(
      contentsOf: root.appendingPathComponent("LxMusic/App/PreviewSupport.swift"),
      encoding: .utf8
    )
    XCTAssertTrue(source.contains("func previewOnlineList"))
    XCTAssertTrue(source.contains("PreviewFakeCommentService"))
    XCTAssertTrue(source.contains("PreviewFakeBoardService"))
  }
}
```

- [ ] **Step 2: 运行确认 RED**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -only-testing:LxMusicTests/PreviewCoverageTests`
Expected: FAIL

- [ ] **Step 3: 扩展 PreviewSupport.swift**

在现有 `PreviewSupport.swift` 中追加以下代码（保留已有内容）：

```swift
// MARK: - 更多示例数据

func previewOnlineList(_ id: String = "l1", _ name: String = "华语经典") -> OnlineSongList {
  OnlineSongList(
    raw: ["id": .string(id), "name": .string(name), "source": .string("wy"),
          "playCount": .string("12.3万"), "total": .number(10)],
    fallbackSource: "wy"
  )
}

func previewBoard(_ id: String = "b1", _ name: String = "飙升榜") -> OnlineBoard {
  OnlineBoard(
    raw: ["bangid": .string(id), "name": .string(name), "source": .string("wy")],
    fallbackSource: "wy"
  )
}

func previewOnlineComment(_ id: Int = 1) -> OnlineComment {
  OnlineComment(
    id: id,
    source: "wy",
    nickName: "预览用户",
    avatarUrl: "",
    content: "这是一条预览评论，用于 Canvas 预览。",
    time: "2026-11-23",
    likes: 12,
    reply: nil,
    subComment: []
  )
}

func previewLyricLine(_ text: String = "预览歌词", time: Double = 0) -> LyricLine {
  LyricLine(time: time, text: text)
}

// MARK: - 更多 fake service

struct PreviewFakeCommentService: CommentProviding {
  func comments(source: String, song: MusicInfo, page: Int, limit: Int, hot: Bool) async throws -> OnlineCommentPage {
    OnlineCommentPage(
      comments: [previewOnlineComment()],
      total: 1,
      page: page,
      limit: limit,
      source: source
    )
  }
}

struct PreviewFakeBoardService: OnlineBoardProviding {
  func boards(source: String) async throws -> OnlineBoardListResult {
    OnlineBoardListResult(list: [previewBoard()], source: source)
  }
  func boardSongs(source: String, bangid: String, page: Int, limit: Int) async throws -> OnlineSearchResult {
    OnlineSearchResult(
      list: [previewSong("s1", "晴天", "周杰伦")],
      allPage: 1, total: 1, limit: limit, source: source
    )
  }
}
```

注意：若 `JSONValue` 无 `.number` case，改用 `.int(10)` 或直接省略 `total` 字段；若 `OnlineComment` / `LyricLine` / `OnlineCommentPage` 的构造签名与上面不同，以源码实际定义为准调整，测试断言仍针对函数名。

- [ ] **Step 4: 运行确认 GREEN**

Run: 同 Step 2
Expected: PASS

---

### Task 2: 按目录批量添加 #Preview

**Files:** 见下表；Test `LxMusicTests/PreviewCoverageTests.swift`

按以下 6 批分别处理（每批可独立提交）：

| 批次 | 目录 | 文件数 | 目标 View 数 |
| --- | --- | --- | --- |
| 1 | `App/`、`DesignSystem/`、`Navigation/` | 6 | 30 |
| 2 | `Features/Comment/`、`Features/Components/`、`Features/Leaderboard/` | 8 | 16 |
| 3 | `Features/Library/` | 9 | 11 |
| 4 | `Features/Player/` | 5 | 5 |
| 5 | `Features/Search/`、`Features/SongList/` | 8 | 11 |
| 6 | `Features/Settings/` | 13 | 24 |

每批的 each-file 规则：

- [ ] **Step 1: 读取文件，识别所有 `struct X: View` / `ViewModifier`**

用 `rg -n "^(private )?struct .*: (View|ViewModifier)" <file>` 确认结构体数量与顺序。

- [ ] **Step 2: 为每个结构体写 `#Preview`**

规则：
  - 已有 `#Preview` 的文件不重复添加（MineView、SearchView、SongListCategoryView、NowPlayingView、SearchBlankView）。
  - 无自定义 init 的 struct 使用 memberwise init：读取其所有 `let` / `var` 存储属性声明，按声明顺序传入 `PreviewContainer.make()` 提供的对象、示例数据或空值。
  - 有自定义 init 的按签名传入（例如 `SongListDetailView(service: PreviewFakeSongListService(), source: "wy", id: "l1", title: "华语经典", playback: container.playback)`）。
  - 回调闭包参数传 `{ }`；`Binding` 参数用 `@State` 本地变量（在 `#Preview` 闭包内声明 `var` 并用 `.constant(...)` 或 `$state`）。
  - 环境对象统一 `.previewEnvironment(container)`；若 View 只需少数环境对象，也可单独 `.environmentObject(...)`。
  - `private` 结构体在文件末尾的 `#Preview` 中直接构造（同文件可见）。
  - `ViewModifier` 用示例内容应用：`Text("预览").modifier(LxFontShadow())`。
  - 不修改生产逻辑，只在文件末尾追加。

- [ ] **Step 3: 编译验证该批**

Run: `xcodebuild build -project LxMusic.xcodeproj -scheme LxMusic -configuration Debug -destination 'generic/platform=iOS Simulator'`
Expected: `** BUILD SUCCEEDED **`。若失败，按错误修正对应预览的参数。

---

### Task 3: 覆盖率测试与最终验证

**Files:** Modify `LxMusicTests/PreviewCoverageTests.swift`

- [ ] **Step 1: 追加覆盖率测试**

```swift
  func testEveryViewFileHasMatchingPreviewCount() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("LxMusic")
    let files = FileManager.default.subpaths(ofDirectory: root)!
      .filter { $0.hasSuffix(".swift") }
    var failures: [String] = []
    for file in files {
      let source = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
      let viewCount = source.components(separatedBy: "\n").filter { line in
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("struct ") &&
          (trimmed.contains(": View {") || trimmed.contains(": ViewModifier {"))
      }.count
      guard viewCount > 0 else { continue }
      let previewCount = source.components(separatedBy: "#Preview").count - 1
      if previewCount < viewCount {
        failures.append("\(file): \(previewCount)/\(viewCount)")
      }
    }
    XCTAssertTrue(failures.isEmpty, "预览覆盖不足:\n\(failures.joined(separator: "\n"))")
  }
```

注意：`FileManager.default.subpaths(ofDirectory:)` 在 Foundation 中返回 `[String]?`，需确认 API 可用性；若不可用，改用 `enumerator(at:includingPropertiesForKeys:)`。

- [ ] **Step 2: 运行覆盖率测试**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -only-testing:LxMusicTests/PreviewCoverageTests`
Expected: PASS（若失败，按输出补齐对应文件的预览）

- [ ] **Step 3: 全量验证**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 16 Pro'`
Expected: 除已知基线 2 个 `PlaybackControllerTests` 失败外，其余全部通过。

---

## Self-Review

- Spec coverage：PreviewSupport 扩展（T1）、全部 View 预览（T2）、覆盖率测试与验证（T3）覆盖设计全部要求。
- Placeholder：无 TBD / TODO；T2 的每文件代码依赖源码属性，规则已明确到可直接实施。
- Type consistency：`PreviewContainer.make()`、`previewEnvironment(_:)`、fake service 名称与 Task 1 一致。

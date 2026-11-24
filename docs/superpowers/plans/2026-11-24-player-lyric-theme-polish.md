# Player Lyric Theme Polish Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让歌词页跟随 app 主题色，并微调播放页黑胶位置、歌词间距、歌词渐隐与高亮字号。

**Architecture:** 3 个独立 story 分别修改 `LyricDetailView`、`NowPlayingView`、共享 `LyricView`；用新增的源码断言测试文件按 TDD 逐个验证，最后统一跑相关测试与 Release 编译。

**Tech Stack:** SwiftUI / Swift 5.9 / XcodeGen / xcodebuild / XCTest

---

### Task 1: LyricDetailView 主题化

**Files:**
- Modify: `LxMusic/Features/Player/LyricDetailView.swift`
- Create: `LxMusicTests/PlayerLyricStyleTests.swift`

- [ ] **Step 1: Write the failing test**

Create `LxMusicTests/PlayerLyricStyleTests.swift`:

```swift
import XCTest

final class PlayerLyricStyleTests: XCTestCase {
  private func source(_ file: String) -> String {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    return try! String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
  }

  func testLyricDetailViewUsesThemeTokens() {
    let s = source("LxMusic/Features/Player/LyricDetailView.swift")
    XCTAssertTrue(s.contains("@EnvironmentObject private var themeManager: LxThemeManager"))
    XCTAssertFalse(s.contains("Color(hex: 0x241640)"))
    XCTAssertFalse(s.contains("Color(hex: 0x101020)"))
    XCTAssertFalse(s.contains("foregroundColor(.white)"))
    XCTAssertFalse(s.contains("Color.white.opacity"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-primary\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-app-background\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-font\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-font-label\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-content-background\")"))
    XCTAssertTrue(s.contains("themeManager.color(\"c-border-background\")"))
  }
}
```

- [ ] **Step 2: Sync Xcode project and verify test fails**

Run:
```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -derivedDataPath /var/folders/st/d8t7d7wx5f71xq1rzj9s32q40000gn/T/opencode/deriveddata-lyric \
  -only-testing:LxMusicTests/PlayerLyricStyleTests/testLyricDetailViewUsesThemeTokens -quiet
```
Expected: FAIL（断言 `themeManager` / token 不存在）。

- [ ] **Step 3: Implement minimal code**

In `LxMusic/Features/Player/LyricDetailView.swift`:

Add after `@Environment(\.dismiss) private var dismiss`:
```swift
  @EnvironmentObject private var themeManager: LxThemeManager
```

Replace `background`:
```swift
  private var background: some View {
    ZStack {
      LinearGradient(
        colors: [
          themeManager.color("c-primary").opacity(0.28),
          themeManager.color("c-main-background"),
          themeManager.color("c-app-background")
        ],
        startPoint: .top,
        endPoint: .bottom
      )
      RadialGradient(
        colors: [themeManager.color("c-primary").opacity(0.35), .clear],
        center: UnitPoint(x: 0.5, y: -0.05),
        startRadius: 0,
        endRadius: 340
      )
      .blur(radius: 26)
    }
    .ignoresSafeArea()
  }
```

Replace colors in `header`: title `.foregroundColor(themeManager.color("c-font"))`, song title `.foregroundColor(themeManager.color("c-font-label"))`, both button icons `.foregroundColor(themeManager.color("c-font"))`, both button backgrounds `.background(themeManager.color("c-font").opacity(0.08))`.

Replace colors in `controls`: hint `.foregroundColor(themeManager.color("c-font-label"))`, offset text `.foregroundColor(themeManager.color("c-primary"))`, offset background `.background(themeManager.color("c-font").opacity(0.07))`, chip text `highlighted ? themeManager.color("c-font") : themeManager.color("c-font-label")`, chip background `themeManager.color("c-font").opacity(highlighted ? 0.15 : 0.07)`, control area fill `themeManager.color("c-content-background").opacity(0.35)`, top hairline `themeManager.color("c-border-background")`.

Replace in toast overlay: text `.foregroundColor(themeManager.color("c-font"))`, background `themeManager.color("c-content-background").opacity(0.96)`, stroke `themeManager.color("c-border-background")`.

- [ ] **Step 4: Verify test passes**

Run the same `xcodebuild test -only-testing:...` command from Step 2.
Expected: PASS.

- [ ] **Step 5: Commit（仅用户明确授权时执行）**

```bash
git add LxMusic/Features/Player/LyricDetailView.swift LxMusicTests/PlayerLyricStyleTests.swift
git commit -m "feat: theme LyricDetailView colors"
```

---

### Task 2: NowPlayingView 布局微调

**Files:**
- Modify: `LxMusic/Features/Player/NowPlayingView.swift`
- Test: `LxMusicTests/PlayerLyricStyleTests.swift`

- [ ] **Step 1: Write the failing test**

Append to `PlayerLyricStyleTests.swift`:
```swift
  func testNowPlayingStageSpacingAndDiscOffset() {
    let s = source("LxMusic/Features/Player/NowPlayingView.swift")
    XCTAssertTrue(s.contains(".padding(.top, 12)"))
    XCTAssertTrue(s.contains("Spacer(minLength: 20)"))
    XCTAssertFalse(s.contains("Spacer(minLength: 10)"))
    XCTAssertFalse(s.contains("Spacer(minLength: 8)"))
  }
```

- [ ] **Step 2: Verify test fails**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -derivedDataPath /var/folders/st/d8t7d7wx5f71xq1rzj9s32q40000gn/T/opencode/deriveddata-lyric \
  -only-testing:LxMusicTests/PlayerLyricStyleTests/testNowPlayingStageSpacingAndDiscOffset -quiet
```
Expected: FAIL.

- [ ] **Step 3: Implement minimal code**

In `LxMusic/Features/Player/NowPlayingView.swift`, inside `middleStage` replace:
```swift
        Spacer(minLength: 10)
```
with:
```swift
        Spacer(minLength: 20)
```
and replace:
```swift
        Spacer(minLength: 8)
```
with:
```swift
        Spacer(minLength: 20)
```

In `disc(side:)` add `.padding(.top, 12)` after the outermost frame. Resulting tail of `disc(side:)`:
```swift
      .rotationEffect(.degrees(angle))
    }
    .frame(width: side + 32, height: side + 32)
    .padding(.top, 12)
  }
```

- [ ] **Step 4: Verify test passes**

Run the Step 2 command. Expected: PASS.

- [ ] **Step 5: Commit（仅用户明确授权时执行）**

```bash
git add LxMusic/Features/Player/NowPlayingView.swift LxMusicTests/PlayerLyricStyleTests.swift
git commit -m "feat: adjust player disc offset and lyric spacing"
```

---

### Task 3: LyricView 渐隐与高亮字号

**Files:**
- Modify: `LxMusic/Features/Player/LyricView.swift`
- Test: `LxMusicTests/PlayerLyricStyleTests.swift`

- [ ] **Step 1: Write the failing test**

Append to `PlayerLyricStyleTests.swift`:
```swift
  func testLyricViewUsesFadeMaskAndLargerActiveFont() {
    let s = source("LxMusic/Features/Player/LyricView.swift")
    XCTAssertTrue(s.contains(".mask("))
    XCTAssertTrue(s.contains("Gradient(stops:"))
    XCTAssertTrue(s.contains("fontSize + 2"))
  }
```

- [ ] **Step 2: Verify test fails**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -derivedDataPath /var/folders/st/d8t7d7wx5f71xq1rzj9s32q40000gn/T/opencode/deriveddata-lyric \
  -only-testing:LxMusicTests/PlayerLyricStyleTests/testLyricViewUsesFadeMaskAndLargerActiveFont -quiet
```
Expected: FAIL.

- [ ] **Step 3: Implement minimal code**

In `LxMusic/Features/Player/LyricView.swift`, add a computed mask before `var body`:
```swift
  private var fadeMask: some View {
    LinearGradient(
      stops: [
        .init(color: .clear, location: 0),
        .init(color: .black, location: 0.3),
        .init(color: .black, location: 0.7),
        .init(color: .clear, location: 1)
      ],
      startPoint: .top,
      endPoint: .bottom
    )
  }
```

Apply to the `ScrollView` in `body` — after the closing brace of the `ScrollView` closure chain, add:
```swift
        .mask(fadeMask)
```
so the chain ends like:
```swift
        .onAppear {
          if let index = activeIndex {
            proxy.scrollTo(index, anchor: Self.scrollAnchor)
          }
        }
        .mask(fadeMask)
      }
    }
  }
```

In `lineView`, change only the active line font:
```swift
      Text(line.text)
        .font(.system(size: isActive ? fontSize + 2 : fontSize, weight: isActive ? .bold : .regular))
```

- [ ] **Step 4: Verify test passes**

Run the Step 2 command. Expected: PASS.

- [ ] **Step 5: Commit（仅用户明确授权时执行）**

```bash
git add LxMusic/Features/Player/LyricView.swift LxMusicTests/PlayerLyricStyleTests.swift
git commit -m "feat: fade lyric edges and enlarge active line"
```

---

### Task 4: 统一验证

**Files:** 无新增

- [ ] **Step 1: Run all story tests together**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -derivedDataPath /var/folders/st/d8t7d7wx5f71xq1rzj9s32q40000gn/T/opencode/deriveddata-lyric \
  -only-testing:LxMusicTests/PlayerLyricStyleTests \
  -only-testing:LxMusicTests/PreviewCoverageTests/testEveryViewFileHasMatchingPreviewCount \
  -only-testing:LxMusicTests/GlobalLayoutTests/testAllCustomTitleBarsAreCentered \
  -only-testing:LxMusicTests/GlobalLayoutTests/testTitleBarsAvoidZStackSpacerThatInflatesHeightOnIOS15 \
  -only-testing:LxMusicTests/GlobalLayoutTests/testCommentEntryUsesInjectedOnlineService \
  -quiet
```
Expected: exit=0.

- [ ] **Step 2: Release build check**

```bash
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/release \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```
Expected: `** BUILD SUCCEEDED **`.

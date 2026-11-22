# Global Layout Adjustments Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把顶部菜单按钮与抽屉改到右侧、队列按钮移到迷你播放条最右、迷你播放条贴底并抬高控制按钮避开 Home Indicator。

**Architecture:** 复用现有 `DrawerTabShell` 导航壳与 `LxPlayerBar` 迷你播放条骨架。抽屉方向由 `common.drawerLayoutPosition` 默认值驱动，菜单按钮位置在 topBar 内调整；队列按钮的回调从 shell 转移到播放条；播放条贴底通过 `safeAreaInset` 保持，内部用 `.padding(.bottom, 14)` + 背景 `.ignoresSafeArea(.bottom)` 实现视觉贴底与按钮抬高。

**Tech Stack:** SwiftUI / Swift 5 / Xcode 16、 XCTest 源码级测试、xcodegen 生成的 `LxMusic.xcodeproj`、TrollStore 未签名 IPA。

---

### Task 1: 默认值改为右侧 + 测试（RED→GREEN）

**Files:**
- Modify: `LxMusic/Core/Settings/LxSettings.swift:24-26`
- Test: `LxMusicTests/LxSettingsTests.swift:14`

- [ ] **Step 1: 改测试断言为 right（RED）**

把 `LxMusicTests/LxSettingsTests.swift:14`：
```swift
    XCTAssertEqual(s.string("common.drawerLayoutPosition"), "left")
```
改为：
```swift
    XCTAssertEqual(s.string("common.drawerLayoutPosition"), "right")
```

- [ ] **Step 2: 运行测试确认失败**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build/test-layout CODE_SIGNING_ALLOWED=NO -only-testing:LxMusicTests/LxSettingsTests`
Expected: FAIL，断言 `"right" != "left"`

- [ ] **Step 3: 改默认值（GREEN）**

`LxMusic/Core/Settings/LxSettings.swift` 的 defaultsMap 中：
```swift
      "common.drawerLayoutPosition": "left",
```
改为：
```swift
      "common.drawerLayoutPosition": "right",
```

- [ ] **Step 4: 运行测试确认通过**

Run: 同 Step 2 命令。
Expected: PASS，`LxSettingsTests` 全绿。

- [ ] **Step 5: 提交**

```bash
git add LxMusic/Core/Settings/LxSettings.swift LxMusicTests/LxSettingsTests.swift
git commit -m "fix: default drawer position to right"
```

---

### Task 2: 汉堡按钮移到 topBar 右侧（源码级测试 + 实现）

**Files:**
- Modify: `LxMusic/Navigation/DrawerTabShell.swift:155-188`
- Test: 新建 `LxMusicTests/GlobalLayoutTests.swift`

- [ ] **Step 1: 写失败测试（RED）**

新建 `LxMusicTests/GlobalLayoutTests.swift`：
```swift
import XCTest
@testable import LxMusic

@MainActor
final class GlobalLayoutTests: XCTestCase {
  private func source(_ relative: String) -> String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent(relative)
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  func testMenuButtonSitsAfterSpacerInTopBar() {
    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    let topBar = shell.components(separatedBy: "private var topBar").last ?? ""
    let spacer = topBar.range(of: "Spacer()")
    let menu = topBar.range(of: "line.3.horizontal")
    XCTAssertNotNil(spacer)
    XCTAssertNotNil(menu)
    XCTAssertEqual(menu!.lowerBound > spacer!.lowerBound, true,
                   "菜单按钮应在 Spacer() 之后（即 topBar 右侧）")
  }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build/test-layout CODE_SIGNING_ALLOWED=NO -only-testing:LxMusicTests/GlobalLayoutTests`
Expected: FAIL（菜单按钮当前在 Spacer 之前）

- [ ] **Step 3: 移动按钮到 Spacer 之后（GREEN）**

`LxMusic/Navigation/DrawerTabShell.swift` 的 `topBar` 从当前：
```swift
  private var topBar: some View {
    HStack(spacing: 12) {
      Button {
        setDrawer(open: true)
      } label: {
        Image(systemName: "line.3.horizontal")
          .font(.system(size: 18, weight: .medium))
          .foregroundColor(themeManager.color("c-font"))
          .frame(width: 36, height: 36)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      Text(i18n.t(selectedTab.titleKey))
        .font(.system(size: 18, weight: .bold))
        .foregroundColor(themeManager.color("c-font"))

      Spacer()

      Button(action: onOpenQueue) {
        Image("QueueList")
          .renderingMode(.template)
          .resizable()
          .scaledToFit()
          .frame(width: 19, height: 19)
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(width: 36, height: 36)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
  }
```
改为（队列按钮本 Task 先保留在原位，Task 3 再移除；本 Task 只把菜单按钮移到 Spacer 之后）：
```swift
  private var topBar: some View {
    HStack(spacing: 12) {
      Text(i18n.t(selectedTab.titleKey))
        .font(.system(size: 18, weight: .bold))
        .foregroundColor(themeManager.color("c-font"))

      Spacer()

      Button {
        setDrawer(open: true)
      } label: {
        Image(systemName: "line.3.horizontal")
          .font(.system(size: 18, weight: .medium))
          .foregroundColor(themeManager.color("c-font"))
          .frame(width: 36, height: 36)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      Button(action: onOpenQueue) {
        Image("QueueList")
          .renderingMode(.template)
          .resizable()
          .scaledToFit()
          .frame(width: 19, height: 19)
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(width: 36, height: 36)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
  }
```

- [ ] **Step 4: 运行测试确认通过**

Run: 同 Step 2 命令。Expected: PASS。

- [ ] **Step 5: 提交**

```bash
git add LxMusic/Navigation/DrawerTabShell.swift LxMusicTests/GlobalLayoutTests.swift
git commit -m "feat: move drawer menu button to top-right"
```

---

### Task 3: 队列按钮移到播放条最右 + 移除顶栏队列按钮

**Files:**
- Modify: `LxMusic/Navigation/LxPlayerBar.swift:8-67`
- Modify: `LxMusic/Navigation/DrawerTabShell.swift:142-152`、`155-188`
- Test: `LxMusicTests/GlobalLayoutTests.swift`

`RootView` 无需改动：`onOpenQueue: { showQueue = true }` 保持原样，由 shell 原样转发给播放条。

- [ ] **Step 1: 写失败测试（RED）**

在 `LxMusicTests/GlobalLayoutTests.swift` 的 `GlobalLayoutTests` 类中追加两个测试：
```swift
  func testQueueButtonLivesInPlayerBarNotTopBar() {
    let playerBar = source("LxMusic/Navigation/LxPlayerBar.swift")
    XCTAssertTrue(playerBar.contains("onOpenQueue"), "播放条应接收 onOpenQueue")
    XCTAssertTrue(playerBar.contains("Image(\"QueueList\")"), "播放条应含队列图标")

    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    let topBar = shell.components(separatedBy: "private var topBar").last ?? ""
    XCTAssertFalse(topBar.contains("QueueList"), "顶栏不应再有队列按钮")
  }

  func testPlayerBarButtonsRaisedAboveHomeIndicator() {
    let playerBar = source("LxMusic/Navigation/LxPlayerBar.swift")
    XCTAssertTrue(playerBar.contains(".padding(.bottom, 14)"),
                  "按钮行需底部 padding 抬高避开 Home Indicator")
    XCTAssertTrue(playerBar.contains(".ignoresSafeArea(.bottom)"),
                  "背景需延伸覆盖 Home Indicator 区域")
  }
```

- [ ] **Step 2: 运行测试确认失败**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build/test-layout CODE_SIGNING_ALLOWED=NO -only-testing:LxMusicTests/GlobalLayoutTests`
Expected: FAIL（播放条尚无 onOpenQueue / QueueList / padding / ignoresSafeArea）

- [ ] **Step 3: 给 LxPlayerBar 加 onOpenQueue、队列按钮、贴底 padding（GREEN 第一步）**

在 `LxMusic/Navigation/LxPlayerBar.swift`：

属性区（第 11-12 行 `let onTap` / `let onJumpList` 之后）新增：
```swift
  let onOpenQueue: () -> Void
```

HStack 末尾（`controlButton("forward.fill"...)` 之后，第 50 行之后）新增队列按钮，沿用顶栏队列图标样式：
```swift
            Button(action: onOpenQueue) {
              Image("QueueList")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 19, height: 19)
                .foregroundColor(themeManager.color("c-font-label"))
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
```

把主行 padding 从（第 52-53 行）：
```swift
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
```
改为（加底部 14，抬高按钮）：
```swift
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
          .padding(.bottom, 14)
```

把背景（第 63-66 行）：
```swift
        .background(
          themeManager.color("c-content-background").opacity(0.96)
            .background(.ultraThinMaterial)
        )
```
改为（背景延伸覆盖 Home Indicator 区）：
```swift
        .background(
          themeManager.color("c-content-background").opacity(0.96)
            .background(.ultraThinMaterial)
            .ignoresSafeArea(.bottom)
        )
```

- [ ] **Step 4: DrawerTabShell 转发 onOpenQueue 给播放条、删除顶栏队列按钮（GREEN 第二步）**

`LxMusic/Navigation/DrawerTabShell.swift`：保留 `let onOpenQueue: () -> Void` 属性、init 参数、`self.onOpenQueue = onOpenQueue`（RootView 继续传入，不动）。

`safeAreaInset` 中的 `LxPlayerBar(...)` 增加 `onOpenQueue` 转发参数（当前调用缺该参数，编译会报，需补上）：
```swift
      LxPlayerBar(
        player: container.player,
        playback: playback,
        onTap: onOpenPlayer,
        onJumpList: {
          lastTabRaw = LxNavTab.love.rawValue
          onJumpList()
        },
        onOpenQueue: onOpenQueue
      )
```

`topBar` 删除整个队列按钮块（`Button(action: onOpenQueue) { ... }.buttonStyle(.plain)`），只保留标题、Spacer、菜单按钮。删除后 `topBar` 应为：
```swift
  private var topBar: some View {
    HStack(spacing: 12) {
      Text(i18n.t(selectedTab.titleKey))
        .font(.system(size: 18, weight: .bold))
        .foregroundColor(themeManager.color("c-font"))

      Spacer()

      Button {
        setDrawer(open: true)
      } label: {
        Image(systemName: "line.3.horizontal")
          .font(.system(size: 18, weight: .medium))
          .foregroundColor(themeManager.color("c-font"))
          .frame(width: 36, height: 36)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
  }
```

- [ ] **Step 5: 运行测试确认通过**

Run: 同 Step 2 命令。Expected: PASS。

- [ ] **Step 6: 提交**

```bash
git add LxMusic/Navigation/LxPlayerBar.swift LxMusic/Navigation/DrawerTabShell.swift LxMusicTests/GlobalLayoutTests.swift
git commit -m "feat: move queue button to mini player and pin bar to bottom"
```

---

### Task 4: 全量验证与交付 IPA

**Files:**
- 无源码改动；产出 `LxMusic-unsigned.ipa`

- [ ] **Step 1: 全量测试**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build/test-layout CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E "Executed .* tests|TEST (SUCCEEDED|FAILED)" | tail -3`
Expected: `476+ tests, 0 failures`，`TEST SUCCEEDED`。

- [ ] **Step 2: 模拟器视觉验证（浅色 + 深色）**

深色外观下启动截图，确认：右上汉堡按钮、播放条最右队列按钮、播放条背景贴底且控制按钮不被 Home Indicator 横条遮挡。

Run（示例）:
```bash
xcrun simctl ui booted appearance dark
xcrun simctl install booted build/test-layout/Build/Products/Debug-iphonesimulator/LxMusic.app
xcrun simctl launch booted com.hopedeng.lxmusic
sleep 4
xcrun simctl io booted screenshot /tmp/layout-final.png
```

- [ ] **Step 3: 构建 iOS 15.4 Release 并打包 IPA**

```bash
xcodebuild build -project LxMusic.xcodeproj -scheme LxMusic -configuration Release -sdk iphoneos -derivedDataPath build/ios154c CODE_SIGNING_ALLOWED=NO
APP=build/ios154c/Build/Products/Release-iphoneos/LxMusic.app
/usr/libexec/PlistBuddy -c "Print :MinimumOSVersion" "$APP/Info.plist"     # 期望 15.4
nm -u "$APP/LxMusic" | grep -i NSNotFound                                  # 期望为空
rm -rf build/ipa && mkdir -p build/ipa/Payload
cp -R "$APP" build/ipa/Payload/
rm -f LxMusic-unsigned.ipa
cd build/ipa && zip -q -9 -r ../../LxMusic-unsigned.ipa Payload && cd ../..
unzip -l LxMusic-unsigned.ipa | grep "Payload/LxMusic.app/Info.plist"      # 确认目录层级正确
shasum -a 256 LxMusic-unsigned.ipa
```

Expected: `Payload/LxMusic.app/` 层级正确、MinimumOSVersion=15.4、无 NSNotFound 符号、IPA 生成。

- [ ] **Step 4: 提交收尾（若有 docs 更新）**

```bash
git status --short
```

若 Backlog/文档有更新则一并提交；否则无需提交。

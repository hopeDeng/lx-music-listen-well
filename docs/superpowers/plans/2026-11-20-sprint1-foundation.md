# Sprint 1 地基 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 为「复刻 lx-music-mobile」打地基：iOS16 升级、16 主题移植、i18n 移植、全量设置模型、Drawer+5Tab+PlayerBar 导航壳。

**Architecture:** 保留 Core 层。新增 token 化主题系统（Node 脚本把 Android themes.ts 转 JSON 资源，Swift 复刻 `buildActiveThemeColors` 派生语义色）、i18n（lang JSON + 插值）、LxSettings（defaultSetting.ts 全量键）。导航壳复刻 Android 抽屉+横向分页+底部播放条。旧 `LxTheme` 静态 API 改为由活动主题驱动，保证现有视图继续编译。

**Tech Stack:** SwiftUI（iOS16+ NavigationStack/TabView）、JavaScriptCore（已有）、XcodeGen、XCTest。

**权威参考（Android 源码，相对 lx-music-mobile/）：**
- 主题：`src/theme/themes/themes.ts`（16 主题原始数据）、`src/theme/themes/index.ts:48 buildActiveThemeColors`（语义色派生）
- i18n：`src/lang/{zh-cn,zh-tw,en-us}.json`（520 键，`{num}`/`{name}` 插值）
- 设置：`src/config/defaultSetting.ts`（91 行全量键）
- 导航：`src/config/constant.ts:101 NAV_MENUS`、`src/components/player/PlayerBar/`

**工程约定：** 逻辑层 TDD（LxMusicTests）；UI 层构建+模拟器启动+截图。每 Task 结束提交。构建命令：
```bash
cd /Users/hope_deng/works/mine/lx-music/lx-music-ios
xcodegen generate
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build
```

---

### Task 1: 升级部署目标到 iOS 16.0

**Files:**
- Modify: `project.yml`（`options.deploymentTarget.iOS` 与 `settings.base.IPHONEOS_DEPLOYMENT_TARGET`）

- [ ] **Step 1: 改 project.yml**

把两处 `"15.0"` 改为 `"16.0"`：
```yaml
options:
  deploymentTarget:
    iOS: "16.0"
settings:
  base:
    IPHONEOS_DEPLOYMENT_TARGET: "16.0"
```

- [ ] **Step 2: 重新生成工程并构建**

Run: `xcodegen generate && xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add project.yml LxMusic.xcodeproj
git commit -m "chore: bump deployment target to iOS 16"
```

---

### Task 2: 主题数据移植脚本（themes.ts → themes.json）

**Files:**
- Create: `Tools/theme-export/export.mjs`
- Create: `LxMusic/Resources/themes.json`（脚本产物，需提交）

- [ ] **Step 1: 写导出脚本**

`Tools/theme-export/export.mjs`：读取 Android themes.ts，剥离 `export default` 与注释，解析为 JSON 写入资源目录。
```js
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const src = resolve(here, '../../lx-music-mobile/src/theme/themes/themes.ts')
const out = resolve(here, '../../LxMusic/Resources/themes.json')

let text = readFileSync(src, 'utf8')
text = text.replace(/\/\*[\s\S]*?\*\//g, '')          // 块注释
text = text.replace(/^\s*\/\/.*$/gm, '')              // 行注释
text = text.replace(/export\s+default\s*/, '')        // export default
text = text.replace(/;\s*$/, '')                      // 结尾分号
const themes = JSON.parse(text)
if (!Array.isArray(themes) || themes.length !== 16) {
  throw new Error(`expected 16 themes, got ${themes.length}`)
}
mkdirSync(dirname(out), { recursive: true })
writeFileSync(out, JSON.stringify(themes))
console.log(`wrote ${themes.length} themes -> ${out}`)
```

- [ ] **Step 2: 运行并验证**

Run: `node Tools/theme-export/export.mjs`
Expected: `wrote 16 themes -> .../themes.json`
Run: `node -e "const t=require('./LxMusic/Resources/themes.json'); console.log(t.length, t[0].id, Object.keys(t[0].config.themeColors).length)"`
Expected: `16 green` + token 数（约 230+）

- [ ] **Step 3: 把 themes.json 加入工程资源**

确认 `project.yml` 的 `sources: - path: LxMusic` 已涵盖 Resources（XcodeGen 自动纳入）。重新生成：`xcodegen generate`。

- [ ] **Step 4: Commit**

```bash
git add Tools/theme-export/export.mjs LxMusic/Resources/themes.json LxMusic.xcodeproj
git commit -m "feat: export Android themes to bundled themes.json"
```

---

### Task 3: 主题颜色解析与语义派生（TDD）

**Files:**
- Create: `LxMusic/DesignSystem/LxThemeModel.swift`
- Test: `LxMusicTests/LxThemeModelTests.swift`

复刻 `buildActiveThemeColors`：解析 `rgb()/rgba()/#hex`，解析 extInfo 的 `var(token)` 引用，派生语义 token。

- [ ] **Step 1: 写失败测试**

`LxMusicTests/LxThemeModelTests.swift`：
```swift
import XCTest
@testable import LxMusic

final class LxThemeModelTests: XCTestCase {
  func testParseRGB() {
    let c = LxColorParser.parse("rgb(77, 175, 124)")
    XCTAssertEqual(c?.red ?? 0, 77/255, accuracy: 0.001)
    XCTAssertEqual(c?.green ?? 0, 175/255, accuracy: 0.001)
    XCTAssertEqual(c?.blue ?? 0, 124/255, accuracy: 0.001)
    XCTAssertEqual(c?.alpha ?? 0, 1, accuracy: 0.001)
  }

  func testParseRGBA() {
    let c = LxColorParser.parse("rgba(69, 158, 112, 0.90)")
    XCTAssertEqual(c?.alpha ?? 0, 0.9, accuracy: 0.001)
  }

  func testParseHex() {
    let c = LxColorParser.parse("#4baed5")
    XCTAssertEqual(c?.red ?? 0, 0x4b/255, accuracy: 0.001)
    XCTAssertEqual(c?.blue ?? 0, 0xd5/255, accuracy: 0.001)
  }

  func testActiveThemeDerivesSemanticTokens() throws {
    let url = Bundle.main.url(forResource: "themes", withExtension: "json")!
    let themes = try JSONDecoder().decode([LxRawTheme].self, from: Data(contentsOf: url))
    let green = themes.first { $0.id == "green" }!
    let active = LxActiveTheme(raw: green)
    // c-font = c-850, c-font-label = c-450
    XCTAssertEqual(active.color("c-font"), active.color("c-850"))
    XCTAssertEqual(active.color("c-font-label"), active.color("c-450"))
    // c-content-background = c-primary-light-1000
    XCTAssertEqual(active.color("c-content-background"), active.color("c-primary-light-1000"))
    XCTAssertNotNil(active.color("c-primary"))
  }

  func testExtInfoVarResolution() throws {
    let url = Bundle.main.url(forResource: "themes", withExtension: "json")!
    let themes = try JSONDecoder().decode([LxRawTheme].self, from: Data(contentsOf: url))
    let green = themes.first { $0.id == "green" }!
    let active = LxActiveTheme(raw: green)
    // c-badge-primary = var(c-primary)
    XCTAssertEqual(active.color("c-badge-primary"), active.color("c-primary"))
  }
}
```

- [ ] **Step 2: 运行验证失败**

Run: `xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -only-testing:LxMusicTests/LxThemeModelTests`
Expected: FAIL（类型未定义）

- [ ] **Step 3: 实现 LxThemeModel.swift**

```swift
import SwiftUI

struct LxRGBA: Equatable {
  var red: Double, green: Double, blue: Double, alpha: Double
  var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }
}

enum LxColorParser {
  static func parse(_ raw: String) -> LxRGBA? {
    let s = raw.trimmingCharacters(in: .whitespaces)
    if s.hasPrefix("#") {
      let hex = String(s.dropFirst())
      guard hex.count == 6, let v = UInt(hex, radix: 16) else { return nil }
      return LxRGBA(red: Double((v>>16)&0xFF)/255, green: Double((v>>8)&0xFF)/255, blue: Double(v&0xFF)/255, alpha: 1)
    }
    if s.hasPrefix("rgb") {
      let nums = s.filter { $0.isNumber || $0 == "." || $0 == "," }
        .split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
      guard nums.count >= 3 else { return nil }
      return LxRGBA(red: nums[0]/255, green: nums[1]/255, blue: nums[2]/255, alpha: nums.count >= 4 ? nums[3] : 1)
    }
    return nil
  }
}

struct LxRawTheme: Decodable {
  struct Config: Decodable {
    let themeColors: [String: String]
    let extInfo: [String: String]
  }
  let id: String
  let name: String
  let isDark: Bool
  let isCustom: Bool
  let config: Config
}

struct LxActiveTheme {
  let id: String
  let name: String
  let isDark: Bool
  private let colors: [String: LxRGBA]

  init(raw: LxRawTheme) {
    id = raw.id; name = raw.name; isDark = raw.isDark
    var resolved = raw.config.themeColors
    // extInfo 中的 var(token) 引用解析
    for (k, v) in raw.config.extInfo {
      if v.hasPrefix("var(") {
        let token = String(v.dropFirst(4).dropLast())
        resolved[k] = raw.config.themeColors[token] ?? v
      } else {
        resolved[k] = v
      }
    }
    // 语义派生（对照 buildActiveThemeColors）
    let derivations: [String: String] = [
      "c-font": "c-850", "c-font-label": "c-450",
      "c-primary-font": "c-primary",
      "c-primary-font-hover": "c-primary-alpha-300",
      "c-primary-font-active": "c-primary-dark-100-alpha-200",
      "c-primary-background": "c-primary-light-400-alpha-700",
      "c-primary-background-hover": "c-primary-light-300-alpha-800",
      "c-primary-background-active": "c-primary-light-100-alpha-800",
      "c-primary-input-background": "c-primary-light-400-alpha-700",
      "c-button-font": "c-primary-alpha-100",
      "c-button-font-selected": "c-primary-dark-100-alpha-100",
      "c-button-background": "c-primary-light-400-alpha-700",
      "c-button-background-selected": "c-primary-alpha-600",
      "c-button-background-hover": "c-primary-light-300-alpha-600",
      "c-button-background-active": "c-primary-light-100-alpha-600",
      "c-list-header-border-bottom": "c-primary-alpha-900",
      "c-content-background": "c-primary-light-1000",
      "c-border-background": "c-primary-light-100-alpha-700",
    ]
    for (alias, source) in derivations { resolved[alias] = raw.config.themeColors[source] ?? resolved[source] ?? "" }
    var parsed: [String: LxRGBA] = [:]
    for (k, v) in resolved { if let c = LxColorParser.parse(v) { parsed[k] = c } }
    colors = parsed
  }

  func rgba(_ token: String) -> LxRGBA? { colors[token] }
  func color(_ token: String) -> Color? { colors[token]?.color }
}

enum LxThemeCatalog {
  static let all: [LxRawTheme] = {
    guard let url = Bundle.main.url(forResource: "themes", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let themes = try? JSONDecoder().decode([LxRawTheme].self, from: data) else { return [] }
    return themes
  }()
  static func raw(id: String) -> LxRawTheme? { all.first { $0.id == id } }
}
```

- [ ] **Step 4: 运行验证通过**

Run: `xcodebuild test ... -only-testing:LxMusicTests/LxThemeModelTests`
Expected: PASS（5 用例）

- [ ] **Step 5: Commit**

```bash
git add LxMusic/DesignSystem/LxThemeModel.swift LxMusicTests/LxThemeModelTests.swift
git commit -m "feat: port Android theme color parsing and semantic derivation"
```

---

### Task 4: i18n 移植（TDD）

**Files:**
- Create: `Tools/i18n-export/export.mjs`（复制 lang JSON 到 Resources）
- Create: `LxMusic/Resources/lang/{zh-cn,zh-tw,en-us}.json`
- Create: `LxMusic/Core/I18n/LxI18n.swift`
- Test: `LxMusicTests/LxI18nTests.swift`

- [ ] **Step 1: 复制语言资源**

```bash
mkdir -p LxMusic/Resources/lang
cp ../lx-music-mobile/src/lang/zh-cn.json ../lx-music-mobile/src/lang/zh-tw.json ../lx-music-mobile/src/lang/en-us.json LxMusic/Resources/lang/
```
（XcodeGen 需把 lang 目录作为 folder reference 或展开资源；在 project.yml 的 LxMusic target 增加 resources 处理，见 Step 4。）

- [ ] **Step 2: 写失败测试**

`LxMusicTests/LxI18nTests.swift`：
```swift
import XCTest
@testable import LxMusic

final class LxI18nTests: XCTestCase {
  func testLookupZH() {
    let i18n = LxI18n(langId: "zh-cn")
    XCTAssertEqual(i18n.t("cancel"), "取消")
    XCTAssertEqual(i18n.t("back"), "返回")
  }
  func testInterpolation() {
    let i18n = LxI18n(langId: "zh-cn")
    let s = i18n.t("change_position_music_title", ["name": "晴天"])
    XCTAssertTrue(s.contains("晴天"))
  }
  func testFallbackToKey() {
    let i18n = LxI18n(langId: "zh-cn")
    XCTAssertEqual(i18n.t("__not_exist__"), "__not_exist__")
  }
  func testEN() {
    let i18n = LxI18n(langId: "en-us")
    XCTAssertFalse(i18n.t("cancel").isEmpty)
  }
}
```

- [ ] **Step 3: 运行验证失败**

Run: `xcodebuild test ... -only-testing:LxMusicTests/LxI18nTests`
Expected: FAIL

- [ ] **Step 4: 实现 LxI18n.swift + 资源纳入**

```swift
import Foundation

@MainActor
final class LxI18n: ObservableObject {
  @Published private(set) var langId: String
  private var table: [String: String] = [:]

  init(langId: String) {
    self.langId = langId
    load(langId)
  }

  func setLang(_ id: String) { langId = id; load(id) }

  private func load(_ id: String) {
    let name = id.isEmpty ? "zh-cn" : id
    guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "lang"),
          let data = try? Data(contentsOf: url),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
      table = [:]; return
    }
    table = obj
  }

  func t(_ key: String, _ args: [String: String] = [:]) -> String {
    var s = table[key] ?? key
    for (k, v) in args { s = s.replacingOccurrences(of: "{\(k)}", with: v) }
    return s
  }
}
```
project.yml 的 LxMusic target 增加（确保 lang 子目录资源被打包，保留 subdirectory）：
```yaml
    resources:
      - path: LxMusic/Resources
        buildPhase: resources
```
（若与 sources 重复纳入导致冲突，改用 folder reference：`- path: LxMusic/Resources/lang` 并 `type: folder`。执行时以构建产物含 `lang/zh-cn.json` 为准。）

- [ ] **Step 5: 运行验证通过**

Run: `xcodegen generate && xcodebuild test ... -only-testing:LxMusicTests/LxI18nTests`
Expected: PASS（4 用例）

- [ ] **Step 6: Commit**

```bash
git add LxMusic/Resources/lang LxMusic/Core/I18n/LxI18n.swift LxMusicTests/LxI18nTests.swift project.yml LxMusic.xcodeproj
git commit -m "feat: port i18n with zh-cn/zh-tw/en-us and interpolation"
```

---

### Task 5: 全量设置模型 LxSettings（TDD）

**Files:**
- Create: `LxMusic/Core/Settings/LxSettings.swift`
- Test: `LxMusicTests/LxSettingsTests.swift`

复刻 defaultSetting.ts 全量键（含新年皮肤逻辑：1–2 月默认 happy_new_year）。用 UserDefaults 持久化，键名与 Android 一致以便备份互通。

- [ ] **Step 1: 写失败测试**

```swift
import XCTest
@testable import LxMusic

final class LxSettingsTests: XCTestCase {
  private func make() -> LxSettings {
    let d = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
    return LxSettings(defaults: d)
  }
  func testDefaults() {
    let s = make()
    XCTAssertEqual(s.string("player.togglePlayMethod"), "listLoop")
    XCTAssertEqual(s.string("player.playQuality"), "128k")
    XCTAssertEqual(s.string("common.drawerLayoutPosition"), "left")
    XCTAssertEqual(s.bool("list.isShowSource"), true)
    XCTAssertEqual(s.bool("search.isShowHotSearch"), false)
    XCTAssertEqual(s.double("player.volume"), 1)
  }
  func testSetPersist() {
    let d = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
    let s = LxSettings(defaults: d)
    s.set("player.playQuality", "320k")
    let s2 = LxSettings(defaults: d)
    XCTAssertEqual(s2.string("player.playQuality"), "320k")
  }
  func testThemeDefaultGreenOrNewYear() {
    let s = make()
    let month = Calendar.current.component(.month, from: Date())
    let expected = month < 3 ? "happy_new_year" : "green"
    XCTAssertEqual(s.string("theme.id"), expected)
  }
}
```

- [ ] **Step 2: 运行验证失败**

Run: `xcodebuild test ... -only-testing:LxMusicTests/LxSettingsTests`
Expected: FAIL

- [ ] **Step 3: 实现 LxSettings.swift**

以 defaultSetting.ts 为权威，建默认值字典（String/Bool/Double 混合，用 `Any`），按类型存取。完整键清单见 defaultSetting.ts（执行时逐键对照，不得遗漏）。骨架：
```swift
import Foundation

@MainActor
final class LxSettings: ObservableObject {
  private let defaults: UserDefaults
  private let defaultsMap: [String: Any]
  @Published private(set) var revision = 0

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    var m: [String: Any] = [
      "common.isAutoTheme": false, "common.sourceNameType": "alias",
      "common.shareType": "system", "common.isAgreePact": false,
      "common.autoHidePlayBar": true, "common.drawerLayoutPosition": "left",
      "common.homePageScroll": true, "common.allowProgressBarSeek": true,
      "common.showBackBtn": false, "common.showExitBtn": true,
      "common.useSystemFileSelector": true, "common.alwaysKeepStatusbarHeight": false,
      "player.startupAutoPlay": false, "player.startupPushPlayDetailScreen": false,
      "player.togglePlayMethod": "listLoop", "player.playQuality": "128k",
      "player.isSavePlayTime": false, "player.volume": 1.0, "player.playbackRate": 1.0,
      "player.cacheSize": "1024", "player.timeoutExit": "", "player.timeoutExitPlayed": true,
      "player.isAutoCleanPlayedList": false, "player.isHandleAudioFocus": true,
      "player.isEnableAudioOffload": false, "player.isShowLyricTranslation": false,
      "player.isShowLyricRoma": false, "player.isShowNotificationImage": true,
      "player.isS2t": false, "player.isShowBluetoothLyric": false,
      "player.isShowBluetoothFullLyric": false,
      "playDetail.style.align": "left", "playDetail.vertical.style.lrcFontSize": 210,
      "playDetail.horizontal.style.lrcFontSize": 220, "playDetail.isShowLyricProgressSetting": false,
      "search.isShowHotSearch": false, "search.isShowHistorySearch": false,
      "list.isClickPlayList": false, "list.isShowSource": true, "list.isShowAlbumName": false,
      "list.isShowInterval": true, "list.isSaveScrollLocation": true, "list.addMusicLocationType": "top",
      "download.fileName": "歌名 - 歌手", "sync.enable": false,
      "theme.id": "green", "theme.lightId": "green", "theme.darkId": "black",
      "theme.hideBgDark": false, "theme.dynamicBg": false, "theme.fontShadow": false,
    ]
    if Calendar.current.component(.month, from: Date()) < 3 { m["theme.id"] = "happy_new_year" }
    defaultsMap = m
  }

  func value(_ key: String) -> Any? { defaults.object(forKey: key) ?? defaultsMap[key] }
  func string(_ key: String) -> String { (value(key) as? String) ?? (defaultsMap[key] as? String) ?? "" }
  func bool(_ key: String) -> Bool { (value(key) as? Bool) ?? (defaultsMap[key] as? Bool) ?? false }
  func double(_ key: String) -> Double {
    if let d = value(key) as? Double { return d }
    if let i = value(key) as? Int { return Double(i) }
    return (defaultsMap[key] as? Double) ?? 0
  }
  func set(_ key: String, _ val: Any) { defaults.set(val, forKey: key); revision += 1 }
}
```
（桌面歌词 desktopLyric.* 键 iOS 裁剪，可不纳入默认值；其余键须齐全。）

- [ ] **Step 4: 运行验证通过**

Run: `xcodebuild test ... -only-testing:LxMusicTests/LxSettingsTests`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add LxMusic/Core/Settings/LxSettings.swift LxMusicTests/LxSettingsTests.swift
git commit -m "feat: add full-parity LxSettings model from defaultSetting.ts"
```

---

### Task 6: 主题管理器 + 环境装配

**Files:**
- Create: `LxMusic/DesignSystem/LxThemeManager.swift`
- Modify: `LxMusic/App/AppContainer.swift`（新增 settings/i18n/themeManager）
- Modify: `LxMusic/App/LxMusicApp.swift`（注入环境对象）
- Modify: `LxMusic/DesignSystem/Theme.swift`（静态色改由活动主题驱动）

- [ ] **Step 1: 实现 LxThemeManager**

```swift
import SwiftUI

@MainActor
final class LxThemeManager: ObservableObject {
  @Published private(set) var active: LxActiveTheme
  private let settings: LxSettings

  init(settings: LxSettings) {
    self.settings = settings
    let id = settings.string("theme.id")
    let raw = LxThemeCatalog.raw(id: id) ?? LxThemeCatalog.raw(id: "green")!
    active = LxActiveTheme(raw: raw)
  }

  func apply(id: String) {
    settings.set("theme.id", id)
    if let raw = LxThemeCatalog.raw(id: id) { active = LxActiveTheme(raw: raw) }
  }

  func color(_ token: String, fallback: Color = .gray) -> Color {
    active.color(token) ?? fallback
  }
}
```

- [ ] **Step 2: AppContainer 装配**

在 AppContainer 增加：
```swift
let settings = LxSettings()
let i18n: LxI18n
let themeManager: LxThemeManager
```
init 中（在 appearance 之后）：
```swift
let settings = LxSettings()
self.settings = settings
self.i18n = LxI18n(langId: settings.string("common.langId"))
self.themeManager = LxThemeManager(settings: settings)
```
（注意 `let settings` 属性与 init 内局部变量命名冲突——用 `self.settings = LxSettings()` 直接赋值，i18n/themeManager 依赖它。）

- [ ] **Step 3: LxMusicApp 注入**

`RootView` 环境追加：
```swift
.environmentObject(container.settings)
.environmentObject(container.i18n)
.environmentObject(container.themeManager)
```

- [ ] **Step 4: 旧 LxTheme 静态色桥接活动主题**

把 `Theme.swift` 的 `static let bg/surface/text/dim/red/...` 改为 `static var`，从 `LxThemeManager.shared`（新增静态弱引用或在 AppContainer 设置）读取 token：bg→c-app-background、surface→c-content-background、text→c-font、dim→c-font-label、red→c-primary。为不破坏现有视图，保留所有现有静态名。执行时以「现有视图全部编译通过 + 主题切换生效」为准。

- [ ] **Step 5: 构建 + 模拟器启动验证**

Run: `xcodegen generate && xcodebuild ... build`，安装启动截图。
Expected: BUILD SUCCEEDED，App 启动呈现 green 主题色。

- [ ] **Step 6: Commit**

```bash
git add LxMusic/DesignSystem/LxThemeManager.swift LxMusic/App LxMusic/DesignSystem/Theme.swift
git commit -m "feat: wire theme manager, i18n, settings into app environment"
```

---

### Task 7: 导航壳（Drawer + 5Tab Pager + PlayerBar）

**Files:**
- Create: `LxMusic/Navigation/DrawerTabShell.swift`
- Create: `LxMusic/Navigation/LxPlayerBar.swift`
- Create: `LxMusic/Navigation/DrawerMenu.swift`
- Modify: `LxMusic/App/RootView.swift`（以 DrawerTabShell 取代旧 NavigationView 壳）

复刻 Android：侧边抽屉（左/右可设）+ 横向分页 5 Tab（搜索/歌单/排行榜/我的列表/设置）+ 底部 PlayerBar（封面/歌名歌手/上一曲/播放暂停/下一曲/模式图标/细进度条 seek）。记住上次 Tab。

**参考：** `src/config/constant.ts:101 NAV_MENUS`、`src/components/player/PlayerBar/`、`src/screens/Home/`。

- [ ] **Step 1: 实现 LxPlayerBar**

底部条：左封面（圆角）、中歌名+歌手、右上一曲/播放暂停/下一曲 + 播放模式小图标；底部 2pt 进度条（`player.progress`），可拖动 seek（受 `common.allowProgressBarSeek`）。点击主体打开 PlayDetail（fullScreenCover）。绑定 `PlaybackController`/`PlayerEngine`。主题色用 themeManager。

- [ ] **Step 2: 实现 DrawerMenu + DrawerTabShell**

DrawerTabShell：
- `@State selectedTab`（持久化上次 Tab，UserDefaults 键 `nav.lastTab`）。
- 横向分页用 `TabView(selection:)` + `.tabViewStyle(.page(indexDisplayMode: .never))` 承载 5 页。
- 顶部栏：左菜单按钮（开抽屉）、当前 Tab 标题。
- 抽屉：左/右由 `common.drawerLayoutPosition` 决定，列出 5 导航项（图标+本地化标题），点击切 Tab 并关抽屉；遮罩点击关闭。
- 5 页内容（S1 暂映射现有视图，后续 Sprint 替换为复刻版）：
  - 搜索 → 现有 SearchView
  - 歌单 → 现有 SongListCategoryView（占位，S3 复刻）
  - 排行榜 → 现有 LeaderboardView
  - 我的列表 → 现有 MineView（占位，S4 复刻）
  - 设置 → 现有 SettingsView（占位，S6 复刻）
- 底部 safeAreaInset 放 LxPlayerBar。

- [ ] **Step 3: RootView 接入**

RootView.body 用 `DrawerTabShell(container:)` 取代旧 NavigationView+HomeView 壳；保留下载 toast、错误 alert、PlayDetail fullScreenCover、队列 sheet、环境注入。下线发现页/账号绑定入口（不再可达）。

- [ ] **Step 4: 构建 + 模拟器启动 + 截图验证**

Run: `xcodegen generate && xcodebuild ... build`，安装启动。
验收清单：
- 5 Tab 横向滑动/抽屉点击均可切换，记住上次 Tab。
- 抽屉左/右随设置切换。
- PlayerBar 常驻底部，播放时显示封面/控制，进度条可见。
- 主题色生效（green）。
截图：`xcrun simctl io booted screenshot /tmp/s1-shell.png`。

- [ ] **Step 5: 全量测试 + 打包**

Run: `xcodebuild test ...`（全量），按 README 打包 unsigned IPA。
Expected: 全量测试通过（原 204 + 新增）。

- [ ] **Step 6: Commit**

```bash
git add LxMusic/Navigation LxMusic/App/RootView.swift
git commit -m "feat: replicate drawer + 5-tab pager + player bar navigation shell"
```

---

## Sprint 1 验收
- iOS16 构建通过；16 主题/i18n/全量设置模型就位且有单测。
- 导航壳复刻抽屉+5Tab+PlayerBar，模拟器启动截图对照 Android。
- 全量测试通过，打包 IPA。
- 回顾记入 `docs/superpowers/plans/2026-11-16-agile-backlog.md`（追加 Sprint 5 段）。

## 后续 Sprint（各自单独成计划）
S2 搜索+OnlineList；S3 歌单+排行榜；S4 我的列表；S5 播放详情+播放核心；S6 设置全量+user-api；S7 评论/同步/备份/收尾。
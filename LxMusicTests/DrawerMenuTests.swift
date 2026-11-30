import XCTest
@testable import LxMusic

@MainActor
final class DrawerMenuTests: XCTestCase {
  private func source(_ relative: String) -> String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent(relative)
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  func testDrawerHasAppBrandHeader() {
    XCTAssertEqual(
      BrandMark.title(suffix: "音乐", name: "洛雪音乐"),
      "音乐 · 洛雪音乐"
    )
    let brand = source("LxMusic/DesignSystem/BrandMark.swift")
    XCTAssertTrue(brand.contains("Image(\"logo.media\")"))
    XCTAssertTrue(brand.contains("i18n.t(\"app_name_suffix\")"))
    XCTAssertTrue(brand.contains("i18n.t(\"app_name\")"))
    let drawer = source("LxMusic/Navigation/DrawerMenu.swift")
    XCTAssertTrue(drawer.contains("BrandMark()"))
    XCTAssertFalse(drawer.contains("动听音悦"))
  }

  func testDrawerShowsAboutAfterSettings() {
    let zh = LxI18n(langId: "zh-cn")
    XCTAssertEqual(zh.t("nav_about"), "关于")
    let tw = LxI18n(langId: "zh-tw")
    XCTAssertEqual(tw.t("nav_about"), "關於")
    let en = LxI18n(langId: "en-us")
    XCTAssertEqual(en.t("nav_about"), "About")

    let drawer = source("LxMusic/Navigation/DrawerMenu.swift")
    XCTAssertTrue(drawer.contains("LxNavTab.allCases.map(DrawerEntry.tab) + [.about]"))
    XCTAssertTrue(drawer.contains("case .about"))
    XCTAssertTrue(drawer.contains("return \"nav_about\""))
  }

  func testAboutKeepsInfoIcon() {
    let drawer = source("LxMusic/Navigation/DrawerMenu.swift")
    XCTAssertTrue(drawer.contains("case .about: return \"info.circle\""))
  }

  func testDrawerHasNoBottomActions() {
    let drawer = source("LxMusic/Navigation/DrawerMenu.swift")
    let removed = [
      "drawer_music_manage",
      "back_home",
      "common.exit_app",
      "setting_about",
      "onSettings()",
      "onBackHome()",
      "onExit()",
      "Spacer(minLength: 0)",
      "drawerAction("
    ]
    for token in removed {
      XCTAssertFalse(drawer.contains(token), "抽屉不应再包含 \(token)")
    }
  }

  func testShellAndRootHaveNoExitOrBackHomeCallbacks() {
    let shell = source("LxMusic/Navigation/DrawerTabShell.swift")
    for token in ["onBackHome", "onExit", "onSettings"] {
      XCTAssertFalse(shell.contains(token), "导航壳不应再包含 \(token)")
    }

    let root = source("LxMusic/App/RootView.swift")
    for token in [
      "showExitConfirm",
      "exit_app_tip",
      "common.exit_app",
      "Selector((\"suspend\"))"
    ] {
      XCTAssertFalse(root.contains(token), "RootView 不应再包含 \(token)")
    }
  }

  func testRemovedSettingDefaultsAreGone() {
    let settings = source("LxMusic/Core/Settings/LxSettings.swift")
    XCTAssertFalse(settings.contains("common.showBackBtn"))
    XCTAssertFalse(settings.contains("common.showExitBtn"))

    let basic = source("LxMusic/Features/Settings/BasicSettingsGroup.swift")
    XCTAssertFalse(basic.contains("setting_basic_show_back_btn"))
    XCTAssertFalse(basic.contains("common.showBackBtn"))
    XCTAssertFalse(basic.contains("setting_basic_show_exit_btn"))
    XCTAssertFalse(basic.contains("common.showExitBtn"))
  }

  func testBasicSourceOptionsExcludeDisabledScripts() {
    let enabled = ScriptMeta(
      id: "enabled",
      name: "启用音源",
      description: "",
      version: "",
      author: "",
      homepage: "",
      fileName: "enabled.js"
    )
    let disabled = ScriptMeta(
      id: "disabled",
      name: "停用音源",
      description: "",
      version: "",
      author: "",
      homepage: "",
      fileName: "disabled.js",
      enabled: false
    )
    let bundled = ScriptMeta(
      id: ScriptSourceManager.bundledScriptID,
      name: "内置音源",
      description: "",
      version: "",
      author: "",
      homepage: "",
      fileName: "bundled.js"
    )

    let options = BasicSettingsGroup.apiSourceOptions(
      scripts: [bundled, enabled, disabled],
      defaultLabel: "默认音源"
    )

    XCTAssertEqual(options.map(\.id), ["default", "enabled"])
    XCTAssertEqual(options.map(\.label), ["默认音源", "启用音源"])
  }

  func testRemovedI18nKeysAreGoneFromAllLanguages() throws {
    let langDir = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/lang")
    let removedKeys = [
      "common.exit_app",
      "drawer_music_manage",
      "back_home",
      "exit_app_tip",
      "nav_exit",
      "setting_about",
      "setting_basic_show_back_btn",
      "setting_basic_show_exit_btn"
    ]

    for name in ["zh-cn", "zh-tw", "en-us"] {
      let url = langDir.appendingPathComponent("\(name).json")
      let json = try JSONSerialization.jsonObject(with: try Data(contentsOf: url)) as? [String: String]
      XCTAssertNotNil(json, "\(name).json 应是字符串字典")
      for key in removedKeys {
        XCTAssertNil(json?[key], "\(name).json 不应包含 \(key)")
      }
      XCTAssertNotNil(json?["nav_about"], "\(name).json 应包含 nav_about")
    }
  }
}

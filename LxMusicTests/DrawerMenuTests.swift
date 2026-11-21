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

  func testDrawerFooterHasMusicAndSettings() {
    let i18n = LxI18n(langId: "zh-cn")
    XCTAssertEqual(i18n.t("drawer_music_manage"), "音乐管理")
    XCTAssertEqual(i18n.t("nav_setting"), "设置")
    let drawer = source("LxMusic/Navigation/DrawerMenu.swift")
    XCTAssertTrue(drawer.contains("i18n.t(\"drawer_music_manage\")"))
    XCTAssertTrue(drawer.contains("i18n.t(\"nav_setting\")"))
    XCTAssertTrue(drawer.contains("onSelect(.love)"))
    XCTAssertTrue(drawer.contains("onSettings()"))
  }

  func testDrawerFooterPinnedWithSpacer() {
    let drawer = source("LxMusic/Navigation/DrawerMenu.swift")
    guard let spacer = drawer.range(of: "Spacer(minLength: 0)"),
          let music = drawer.range(of: "i18n.t(\"drawer_music_manage\")"),
          let settings = drawer.range(of: "i18n.t(\"nav_setting\")") else {
      XCTFail("抽屉应包含 Spacer(minLength: 0) 与音乐管理/设置按钮")
      return
    }
    XCTAssertLessThan(spacer.lowerBound, music.lowerBound)
    XCTAssertLessThan(music.lowerBound, settings.lowerBound)
    XCTAssertFalse(drawer.contains("\n      Spacer()\n"))
  }

  func testExitButtonUsesSuspendSemantics() {
    let i18n = LxI18n(langId: "zh-cn")
    XCTAssertEqual(i18n.t("common.exit_app"), "退出应用")
    let drawer = source("LxMusic/Navigation/DrawerMenu.swift")
    XCTAssertTrue(drawer.contains("i18n.t(\"common.exit_app\")"))
    XCTAssertTrue(drawer.contains("onExit()"))
    let root = source("LxMusic/App/RootView.swift")
    XCTAssertTrue(root.contains("showExitConfirm"))
    XCTAssertTrue(root.contains(".alert("))
    XCTAssertTrue(root.contains("UIApplication.shared.perform(Selector((\"suspend\")))"))
    XCTAssertTrue(root.contains("i18n.t(\"common.exit_app\")"))
  }
}

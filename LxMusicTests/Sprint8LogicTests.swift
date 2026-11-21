import XCTest
@testable import LxMusic

final class Sprint8LogicTests: XCTestCase {
  func testFormatNameReplacesSingerFirstThenNameOnce() {
    XCTAssertEqual(
      MusicNameFormatter.format("歌手 - 歌名", name: "晴天", singer: "周杰伦"),
      "周杰伦 - 晴天"
    )
    XCTAssertEqual(
      MusicNameFormatter.format("歌名（歌手）", name: "A歌名B", singer: "X歌手Y"),
      "A歌名B（X歌手Y）" // 先替换歌手→X歌手Y，再替换首个「歌名」→A歌名B
    )
  }
  func testFormatNameNoSingerUsesName() {
    let song = MusicInfo(id: "s1", name: "晴天", singer: "", source: "kw")
    XCTAssertEqual(MusicNameFormatter.title(template: "歌手 - 歌名", song: song), "晴天")
  }
  func testFormatNameNoIDEmpty() {
    let song = MusicInfo(id: "", name: "晴天", singer: "周杰伦", source: "kw")
    XCTAssertEqual(MusicNameFormatter.title(template: "歌名 - 歌手", song: song), "")
  }
  func testThemeDecisionAutoDarkForcesBlack() {
    XCTAssertEqual(ThemeDecision.resolvedID(requested: "green", autoTheme: true, systemDark: true), "black")
    XCTAssertEqual(ThemeDecision.resolvedID(requested: "green", autoTheme: true, systemDark: false), "green")
    XCTAssertEqual(ThemeDecision.resolvedID(requested: "blue", autoTheme: false, systemDark: true), "blue")
  }
  func testThemeDecisionHideBgDark() {
    XCTAssertTrue(ThemeDecision.hideBackgroundImage(isDarkTheme: true, hideBgDark: true))
    XCTAssertFalse(ThemeDecision.hideBackgroundImage(isDarkTheme: true, hideBgDark: false))
    XCTAssertFalse(ThemeDecision.hideBackgroundImage(isDarkTheme: false, hideBgDark: true))
  }
  func testPreferredAppearanceFollowsThemeNotSystem() {
    XCTAssertFalse(ThemeDecision.prefersDarkAppearance(isDarkTheme: false))
    XCTAssertTrue(ThemeDecision.prefersDarkAppearance(isDarkTheme: true))
  }

  @MainActor
  func testThemeManagerSystemAppearanceChangedDrivesEffectiveID() {
    let settings = LxSettings(defaults: UserDefaults(suiteName: "test.s8.theme.\(UUID().uuidString)")!)
    settings.set("common.isAutoTheme", true)
    let manager = LxThemeManager(settings: settings)

    manager.systemAppearanceChanged(isDark: true)
    XCTAssertEqual(manager.effectiveID, "black")

    manager.systemAppearanceChanged(isDark: false)
    XCTAssertEqual(manager.effectiveID, settings.string("theme.id"))
  }

  @MainActor
  func testThemeManagerSettingsChangedRecomputesEffectiveID() {
    let settings = LxSettings(defaults: UserDefaults(suiteName: "test.s8.theme.\(UUID().uuidString)")!)
    let manager = LxThemeManager(settings: settings)
    let requested = settings.string("theme.id")

    manager.systemAppearanceChanged(isDark: true)
    XCTAssertEqual(manager.effectiveID, requested)

    settings.set("common.isAutoTheme", true)
    manager.settingsChanged()
    XCTAssertEqual(manager.effectiveID, "black")

    settings.set("common.isAutoTheme", false)
    manager.settingsChanged()
    XCTAssertEqual(manager.effectiveID, requested)
  }

  @MainActor
  func testThemeManagerHideBgDarkOnlyForDarkTheme() {
    let settings = LxSettings(defaults: UserDefaults(suiteName: "test.s8.theme.\(UUID().uuidString)")!)
    settings.set("theme.hideBgDark", true)
    let manager = LxThemeManager(settings: settings)

    manager.apply(id: "black")
    XCTAssertTrue(manager.shouldHideBackgroundImage)

    manager.apply(id: "green")
    XCTAssertFalse(manager.shouldHideBackgroundImage)
  }
  func testTagInfoContainerEquatable() {
    let tag = OnlineTag(raw: ["id": .string("t1"), "name": .string("热门1")], fallbackSource: "kw")
    let info = OnlineSongListTagInfo(tags: [], hotTag: [tag])
    XCTAssertEqual(info.hotTag.map(\.name), ["热门1"])
    XCTAssertTrue(info.tags.isEmpty)
  }
}

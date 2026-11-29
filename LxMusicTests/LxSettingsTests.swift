import XCTest
@testable import LxMusic

@MainActor
final class LxSettingsTests: XCTestCase {
  private func make() -> LxSettings {
    let d = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
    return LxSettings(defaults: d)
  }
  func testDefaults() {
    let s = make()
    XCTAssertEqual(s.string("player.togglePlayMethod"), "listLoop")
    XCTAssertEqual(s.string("player.playQuality"), "128k")
    XCTAssertEqual(s.string("common.drawerLayoutPosition"), "right")
    XCTAssertEqual(s.bool("list.isShowSource"), true)
    XCTAssertEqual(s.bool("search.isShowHotSearch"), false)
    XCTAssertEqual(s.double("player.volume"), 1)
    XCTAssertEqual(s.double("player.playbackRate"), 1)
    XCTAssertEqual(s.string("player.cacheSize"), "1024")
    XCTAssertEqual(s.double("playDetail.vertical.style.lrcFontSize"), 210)
    XCTAssertEqual(s.double("playDetail.horizontal.style.lrcFontSize"), 220)
    XCTAssertEqual(s.string("download.fileName"), "歌名 - 歌手")
    XCTAssertEqual(s.bool("sync.enable"), false)
    XCTAssertEqual(s.string("common.apiSource"), "")
    XCTAssertEqual(s.string("player.timeoutExit"), "")
    XCTAssertEqual(s.string("theme.lightId"), "green")
    XCTAssertEqual(s.string("theme.darkId"), "black")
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
  func testThemeToggleDefaults() {
    let s = make()
    XCTAssertFalse(s.bool("common.isAutoTheme"))
    XCTAssertFalse(s.bool("theme.hideBgDark"))
    XCTAssertFalse(s.bool("theme.dynamicBg"))
    XCTAssertFalse(s.bool("theme.fontShadow"))
    XCTAssertFalse(s.bool("common.alwaysKeepStatusbarHeight"))
  }

  func testSoundEffectDefaultsAndClamping() {
    let s = make()
    let defaults = SoundEffectSettings(settings: s)
    XCTAssertEqual(defaults.eqGains, Array(repeating: 0, count: 10))
    XCTAssertEqual(defaults.convolutionFileName, "")
    XCTAssertEqual(defaults.mainGain, 10)
    XCTAssertEqual(defaults.sendGain, 0)
    XCTAssertFalse(defaults.pannerEnabled)
    XCTAssertEqual(defaults.pannerRadius, 5)
    XCTAssertEqual(defaults.pannerSpeed, 25)
    XCTAssertEqual(defaults.pitch, 1)

    var edited = SoundEffectSettings(
      eqGains: Array(repeating: 99, count: 10),
      convolutionFileName: "bright-hall.wav",
      mainGain: 99,
      sendGain: -4,
      pannerEnabled: true,
      pannerRadius: 99,
      pannerSpeed: 99,
      pitch: 9
    )
    edited.clamp()
    XCTAssertEqual(edited.eqGains, Array(repeating: 15, count: 10))
    XCTAssertEqual(edited.mainGain, 50)
    XCTAssertEqual(edited.sendGain, 0)
    XCTAssertEqual(edited.pannerRadius, 30)
    XCTAssertEqual(edited.pannerSpeed, 50)
    XCTAssertEqual(edited.pitch, 1.5)

    edited.write(to: s)
    let reread = SoundEffectSettings(settings: s)
    XCTAssertEqual(reread.convolutionFileName, "bright-hall.wav")
    XCTAssertEqual(reread.pitch, 1.5)
  }
}
import XCTest
@testable import LxMusic

@MainActor
final class AppearanceSettingsTests: XCTestCase {
  private let suiteName = "AppearanceSettingsTests"
  private var defaults: UserDefaults!

  override func setUpWithError() throws {
    defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    defaults.removePersistentDomain(forName: suiteName)
  }

  override func tearDownWithError() throws {
    defaults.removePersistentDomain(forName: suiteName)
  }

  func testDefaultsToSystem() {
    let settings = AppearanceSettings(defaults: defaults)
    XCTAssertEqual(settings.theme, .system)
    XCTAssertNil(settings.theme.colorScheme)
  }

  func testPersistsSelection() {
    let settings = AppearanceSettings(defaults: defaults)
    settings.theme = .light
    XCTAssertEqual(defaults.string(forKey: AppearanceSettings.storageKey), "light")

    let reloaded = AppearanceSettings(defaults: defaults)
    XCTAssertEqual(reloaded.theme, .light)
    XCTAssertEqual(reloaded.theme.colorScheme, .light)
  }

  func testDarkSelectionPersists() {
    let settings = AppearanceSettings(defaults: defaults)
    settings.theme = .dark

    let reloaded = AppearanceSettings(defaults: defaults)
    XCTAssertEqual(reloaded.theme, .dark)
    XCTAssertEqual(reloaded.theme.colorScheme, .dark)
  }

  func testInvalidStoredValueFallsBackToSystem() {
    defaults.set("sepia", forKey: AppearanceSettings.storageKey)
    let settings = AppearanceSettings(defaults: defaults)
    XCTAssertEqual(settings.theme, .system)
  }

  func testThemeTitles() {
    XCTAssertEqual(AppTheme.system.title, "跟随系统")
    XCTAssertEqual(AppTheme.light.title, "亮色")
    XCTAssertEqual(AppTheme.dark.title, "暗色")
    XCTAssertEqual(AppTheme.allCases.count, 3)
  }
}

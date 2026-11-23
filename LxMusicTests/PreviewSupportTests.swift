import XCTest

final class PreviewSupportTests: XCTestCase {
  func testProjectEnablesPreviews() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    let yml = try String(contentsOf: root.appendingPathComponent("project.yml"), encoding: .utf8)
    XCTAssertTrue(yml.contains("ENABLE_PREVIEWS: YES"))
  }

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
}

import XCTest
@testable import LxMusic

final class ScriptStoreTests: XCTestCase {
  private var directory: URL!

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: directory)
  }

  func testInstallsBundledDefault() throws {
    let store = ScriptStore(directory: directory)
    let meta = try store.installBundledDefault("// @name 默认\n", name: "默认")
    XCTAssertEqual(meta.name, "默认")
    let loaded = try store.loadCurrentScript()
    XCTAssertEqual(loaded?.script, "// @name 默认\n")
  }

  func testImportsScriptAndParsesMeta() throws {
    let source = directory.appendingPathComponent("flower.js")
    let content = """
    /**
     * @name 野花
     * @description test
     * @version 1.0.0
     * @author someone
     */
    console.log('ok')
    """
    try content.write(to: source, atomically: true, encoding: .utf8)

    let store = ScriptStore(directory: directory.appendingPathComponent("store", isDirectory: true))
    let meta = try store.importScript(from: source)
    XCTAssertEqual(meta.name, "野花")
    XCTAssertEqual(meta.version, "1.0.0")
    let loaded = try store.loadCurrentScript()
    XCTAssertEqual(loaded?.meta.id, meta.id)
    XCTAssertTrue(loaded?.script.contains("console.log") == true)
  }
}

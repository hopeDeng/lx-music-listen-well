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

  func testImportsMultipleScriptsInOrder() throws {
    let fixture = try makeImportedStore(["音源A", "音源B", "音源C"])
    XCTAssertEqual(fixture.store.scripts.map(\.name), ["音源A", "音源B", "音源C"])
    XCTAssertTrue(fixture.store.scripts.allSatisfy(\.enabled))
    XCTAssertEqual(fixture.store.enabledScripts.count, 3)
  }

  func testEnabledStatePersists() throws {
    let fixture = try makeImportedStore(["A", "B"])
    fixture.store.setEnabled(fixture.metas[0].id, enabled: false)

    let reloaded = ScriptStore(directory: fixture.storeDirectory)
    XCTAssertEqual(reloaded.scripts.map(\.enabled), [false, true])
    XCTAssertEqual(reloaded.currentMeta?.id, fixture.metas[1].id)
  }

  func testMoveReordersAndPersists() throws {
    let fixture = try makeImportedStore(["A", "B", "C"])
    fixture.store.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
    XCTAssertEqual(fixture.store.scripts.map(\.name), ["C", "A", "B"])

    let reloaded = ScriptStore(directory: fixture.storeDirectory)
    XCTAssertEqual(reloaded.scripts.map(\.name), ["C", "A", "B"])
  }

  func testRemoveDeletesScriptFile() throws {
    let fixture = try makeImportedStore(["A", "B"])
    let removed = fixture.metas[0]
    let file = fixture.storeDirectory.appendingPathComponent(removed.fileName)
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))

    fixture.store.remove(id: removed.id)
    XCTAssertEqual(fixture.store.scripts.map(\.name), ["B"])
    XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
  }

  func testLoadScriptsOnlyEnabledInOrder() throws {
    let fixture = try makeImportedStore(["A", "B", "C"])
    fixture.store.setEnabled(fixture.metas[1].id, enabled: false)

    let loaded = try fixture.store.loadScripts()
    XCTAssertEqual(loaded.map(\.meta.name), ["A", "C"])
    XCTAssertTrue(loaded.allSatisfy { $0.script.contains("@name") })
  }

  func testMigratesLegacyCurrentMeta() throws {
    let storeDirectory = directory.appendingPathComponent("legacy", isDirectory: true)
    try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
    let legacy = ScriptMeta(
      id: "old",
      name: "旧音源",
      description: "",
      version: "",
      author: "",
      homepage: "",
      fileName: "old.js"
    )
    try JSONEncoder().encode(legacy)
      .write(to: storeDirectory.appendingPathComponent("current.json"), options: .atomic)
    try "// @name 旧音源\n".write(
      to: storeDirectory.appendingPathComponent("old.js"),
      atomically: true,
      encoding: .utf8
    )

    let store = ScriptStore(directory: storeDirectory)
    XCTAssertEqual(store.scripts.count, 1)
    XCTAssertEqual(store.scripts.first?.name, "旧音源")
    XCTAssertEqual(store.scripts.first?.enabled, true)
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: storeDirectory.appendingPathComponent("current.json").path)
    )
    XCTAssertTrue(
      FileManager.default.fileExists(atPath: storeDirectory.appendingPathComponent("catalog.json").path)
    )
  }

  private func makeImportedStore(
    _ names: [String]
  ) throws -> (store: ScriptStore, metas: [ScriptMeta], directory: URL, storeDirectory: URL) {
    let storeDirectory = directory.appendingPathComponent("store-\(UUID().uuidString)", isDirectory: true)
    let store = ScriptStore(directory: storeDirectory)
    var metas: [ScriptMeta] = []
    for name in names {
      let url = directory.appendingPathComponent("\(UUID().uuidString).js")
      try "// @name \(name)\nconsole.log('\(name)')\n"
        .write(to: url, atomically: true, encoding: .utf8)
      metas.append(try store.importScript(from: url))
    }
    return (store, metas, directory, storeDirectory)
  }
}

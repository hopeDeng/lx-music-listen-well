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

  func testSourceReorderDestinationUsesUserScriptsOnly() throws {
    let bundled = ScriptMeta(
      id: ScriptSourceManager.bundledScriptID, name: "内置", description: "", version: "",
      author: "", homepage: "", fileName: "bundled-default.js"
    )
    let a = ScriptMeta(
      id: "a", name: "A", description: "", version: "",
      author: "", homepage: "", fileName: "a.js"
    )
    let b = ScriptMeta(
      id: "b", name: "B", description: "", version: "",
      author: "", homepage: "", fileName: "b.js"
    )
    let c = ScriptMeta(
      id: "c", name: "C", description: "", version: "",
      author: "", homepage: "", fileName: "c.js"
    )
    let scripts = [bundled, a, b, c]
    let centers = ["a": 100.0, "b": 150.0, "c": 200.0]

    XCTAssertEqual(
      SourceReorder.destinationIndex(in: scripts, draggingID: "a", centers: centers, y: 120),
      2
    )
    XCTAssertEqual(
      SourceReorder.destinationIndex(in: scripts, draggingID: "a", centers: centers, y: 175),
      3
    )
    XCTAssertEqual(
      SourceReorder.destinationIndex(in: scripts, draggingID: "a", centers: centers, y: 250),
      4
    )
    XCTAssertEqual(
      SourceReorder.destinationIndex(in: scripts, draggingID: "c", centers: centers, y: 125),
      2
    )
    XCTAssertNil(
      SourceReorder.destinationIndex(
        in: [bundled, a], draggingID: "a", centers: centers, y: 250
      )
    )
  }

  func testSourceReorderCanReorderRejectsBundledAndSingleUserScript() throws {
    let bundled = ScriptMeta(
      id: ScriptSourceManager.bundledScriptID, name: "内置", description: "", version: "",
      author: "", homepage: "", fileName: "bundled-default.js"
    )
    let a = ScriptMeta(
      id: "a", name: "A", description: "", version: "",
      author: "", homepage: "", fileName: "a.js"
    )
    let b = ScriptMeta(
      id: "b", name: "B", description: "", version: "",
      author: "", homepage: "", fileName: "b.js"
    )

    XCTAssertFalse(SourceReorder.canReorder(in: [bundled, a], draggingID: "a"))
    XCTAssertFalse(SourceReorder.canReorder(in: [bundled, a, b], draggingID: ScriptSourceManager.bundledScriptID))
    XCTAssertTrue(SourceReorder.canReorder(in: [bundled, a, b], draggingID: "a"))
  }

  func testSourceReorderReorderedIDsDetectsNoMove() throws {
    let ids = ["bundled-default", "a", "b", "c"]

    XCTAssertEqual(
      SourceReorder.reorderedIDs(ids, from: 1, to: 2),
      ids
    )
    XCTAssertEqual(
      SourceReorder.reorderedIDs(ids, from: 2, to: 1),
      ["bundled-default", "b", "a", "c"]
    )
    XCTAssertEqual(
      SourceReorder.reorderedIDs(ids, from: 1, to: 4),
      ["bundled-default", "b", "c", "a"]
    )
  }

  func testSourceReorderCanMoveAcceptsUserScriptMoves() throws {
    let bundled = ScriptMeta(
      id: ScriptSourceManager.bundledScriptID, name: "内置", description: "", version: "",
      author: "", homepage: "", fileName: "bundled-default.js"
    )
    let a = ScriptMeta(
      id: "a", name: "A", description: "", version: "",
      author: "", homepage: "", fileName: "a.js"
    )
    let b = ScriptMeta(
      id: "b", name: "B", description: "", version: "",
      author: "", homepage: "", fileName: "b.js"
    )
    let c = ScriptMeta(
      id: "c", name: "C", description: "", version: "",
      author: "", homepage: "", fileName: "c.js"
    )
    let scripts = [bundled, a, b, c]

    XCTAssertTrue(SourceReorder.canMove(from: IndexSet(integer: 2), to: 1, in: scripts))
    XCTAssertTrue(SourceReorder.canMove(from: IndexSet(integer: 1), to: 3, in: scripts))
  }

  func testSourceReorderCanMoveRejectsInvalidMoves() throws {
    let bundled = ScriptMeta(
      id: ScriptSourceManager.bundledScriptID, name: "内置", description: "", version: "",
      author: "", homepage: "", fileName: "bundled-default.js"
    )
    let a = ScriptMeta(
      id: "a", name: "A", description: "", version: "",
      author: "", homepage: "", fileName: "a.js"
    )
    let b = ScriptMeta(
      id: "b", name: "B", description: "", version: "",
      author: "", homepage: "", fileName: "b.js"
    )
    let c = ScriptMeta(
      id: "c", name: "C", description: "", version: "",
      author: "", homepage: "", fileName: "c.js"
    )
    let scripts = [bundled, a, b, c]

    XCTAssertFalse(SourceReorder.canMove(from: IndexSet(integer: 0), to: 1, in: scripts))
    XCTAssertFalse(SourceReorder.canMove(from: IndexSet(integer: 1), to: 0, in: scripts))
    XCTAssertFalse(SourceReorder.canMove(from: IndexSet(integer: 1), to: 2, in: scripts))
    XCTAssertFalse(SourceReorder.canMove(from: IndexSet(integer: 2), to: 99, in: scripts))
    XCTAssertFalse(SourceReorder.canMove(from: IndexSet([1, 2]), to: 1, in: scripts))
  }

  func testSourceReorderCanMoveRejectsSingleUserScript() throws {
    let bundled = ScriptMeta(
      id: ScriptSourceManager.bundledScriptID, name: "内置", description: "", version: "",
      author: "", homepage: "", fileName: "bundled-default.js"
    )
    let a = ScriptMeta(
      id: "a", name: "A", description: "", version: "",
      author: "", homepage: "", fileName: "a.js"
    )

    XCTAssertFalse(SourceReorder.canMove(from: IndexSet(integer: 1), to: 2, in: [bundled, a]))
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

  // MARK: - S6-T5 在线导入 / 上限 / 删除回退 / 元数据截断 / 迁移

  private func makeDefaults() -> UserDefaults {
    UserDefaults(suiteName: "ScriptStoreTests.\(UUID().uuidString)")!
  }

  private func makeStore(defaults: UserDefaults? = nil) -> ScriptStore {
    ScriptStore(
      directory: directory.appendingPathComponent("store-\(UUID().uuidString)", isDirectory: true),
      defaults: defaults ?? makeDefaults()
    )
  }

  private func writeFixture(_ content: String) throws -> URL {
    let url = directory.appendingPathComponent("\(UUID().uuidString).js")
    try content.write(to: url, atomically: true, encoding: .utf8)
    return url
  }

  private var onlineScript: String {
    """
    /**
     * @name 在线音源
     * @description online desc
     * @version 2.0.0
     * @author net
     */
    console.log('online')
    """
  }

  func testImportOnlineRejectsNonHTTPURL() async throws {
    let store = makeStore()
    do {
      _ = try await store.importOnline(url: "ftp://example.com/a.js") { _ in Data(self.onlineScript.utf8) }
      XCTFail("expected invalidURL")
    } catch {
      XCTAssertEqual(error as? ScriptStoreError, .invalidURL)
    }
    XCTAssertTrue(store.scripts.isEmpty)
  }

  func testImportOnlineRejectsOversizedScript() async throws {
    let store = makeStore()
    let oversized = Data(repeating: 0x61, count: 9 * 1024 * 1024 + 1)
    do {
      _ = try await store.importOnline(url: "https://example.com/a.js") { _ in oversized }
      XCTFail("expected tooLarge")
    } catch {
      XCTAssertEqual(error as? ScriptStoreError, .tooLarge)
    }
    XCTAssertTrue(store.scripts.isEmpty)
  }

  func testImportOnlineSavesMetaAndScriptFile() async throws {
    let store = makeStore()
    let meta = try await store.importOnline(url: "https://example.com/online.js") { _ in
      Data(self.onlineScript.utf8)
    }
    XCTAssertEqual(meta.name, "在线音源")
    XCTAssertEqual(meta.version, "2.0.0")
    XCTAssertTrue(meta.id.range(of: #"^user_api_\d{3}_\d+$"#, options: .regularExpression) != nil)
    XCTAssertEqual(store.scripts.map(\.id), [meta.id])
    let file = store.directoryURL.appendingPathComponent(meta.fileName)
    XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), onlineScript)
    XCTAssertTrue(meta.allowShowUpdateAlert)
  }

  func testImportLimitTwentyUserScripts() throws {
    let store = makeStore()
    try store.installBundledDefault("// bundled\n", name: "内置")
    for index in 0..<20 {
      let url = try writeFixture("// @name 音源\(index)\n")
      _ = try store.importScript(from: url)
    }
    let url = try writeFixture("// @name 第21个\n")
    XCTAssertThrowsError(try store.importScript(from: url)) { error in
      XCTAssertEqual(error as? ScriptStoreError, .limitReached)
    }
    XCTAssertEqual(store.scripts.count, 21) // 20 用户 + 1 内置
  }

  func testImportOnlineLimitTwentyUserScripts() async throws {
    let store = makeStore()
    for index in 0..<20 {
      let url = try writeFixture("// @name 音源\(index)\n")
      _ = try store.importScript(from: url)
    }
    do {
      _ = try await store.importOnline(url: "https://example.com/a.js") { _ in Data(self.onlineScript.utf8) }
      XCTFail("expected limitReached")
    } catch {
      XCTAssertEqual(error as? ScriptStoreError, .limitReached)
    }
  }

  func testImportedLocalIDUsesUserAPIFormat() throws {
    let store = makeStore()
    let url = try writeFixture("// @name 本地\n")
    let meta = try store.importScript(from: url)
    XCTAssertTrue(meta.id.range(of: #"^user_api_\d{3}_\d+$"#, options: .regularExpression) != nil)
  }

  func testDeleteActiveScriptResetsApiSourceToDefault() throws {
    let defaults = makeDefaults()
    let store = makeStore(defaults: defaults)
    let url = try writeFixture("// @name 激活\n")
    let meta = try store.importScript(from: url)
    defaults.set(meta.id, forKey: "common.apiSource")

    store.delete(id: meta.id)
    XCTAssertTrue(store.scripts.isEmpty)
    XCTAssertEqual(defaults.string(forKey: "common.apiSource"), "default")
    XCTAssertFalse(
      FileManager.default.fileExists(atPath: store.directoryURL.appendingPathComponent(meta.fileName).path)
    )
  }

  func testDeleteInactiveScriptKeepsApiSource() throws {
    let defaults = makeDefaults()
    let store = makeStore(defaults: defaults)
    let first = try store.importScript(from: writeFixture("// @name A\n"))
    let second = try store.importScript(from: writeFixture("// @name B\n"))
    defaults.set(first.id, forKey: "common.apiSource")

    store.delete(id: second.id)
    XCTAssertEqual(defaults.string(forKey: "common.apiSource"), first.id)
    XCTAssertEqual(store.scripts.map(\.id), [first.id])
  }

  func testParseMetaTruncatesLongFields() throws {
    let store = makeStore()
    let name = String(repeating: "名", count: 25)
    let desc = String(repeating: "d", count: 40)
    let author = String(repeating: "a", count: 60)
    let version = String(repeating: "1", count: 40)
    let homepage = "https://example.com/" + String(repeating: "h", count: 1100)
    let content = """
    /**
     * @name \(name)
     * @description \(desc)
     * @author \(author)
     * @version \(version)
     * @homepage \(homepage)
     */
    """
    let meta = try store.importScript(from: writeFixture(content))
    XCTAssertEqual(meta.name, String(name.prefix(24)) + "...")
    XCTAssertEqual(meta.description, String(desc.prefix(36)) + "...")
    XCTAssertEqual(meta.author, String(author.prefix(56)) + "...")
    XCTAssertEqual(meta.version, String(version.prefix(36)) + "...")
    XCTAssertEqual(meta.homepage, String(homepage.prefix(1024)) + "...")
  }

  func testAllowShowUpdateAlertPersists() throws {
    let defaults = makeDefaults()
    let store = makeStore(defaults: defaults)
    let meta = try store.importScript(from: writeFixture("// @name A\n"))
    XCTAssertTrue(meta.allowShowUpdateAlert)
    store.setAllowShowUpdateAlert(meta.id, enabled: false)

    let reloaded = ScriptStore(directory: store.directoryURL, defaults: defaults)
    XCTAssertEqual(reloaded.scripts.first?.allowShowUpdateAlert, false)
  }

  func testDisablingActiveScriptSelectsFirstEnabled() throws {
    let defaults = makeDefaults()
    let store = makeStore(defaults: defaults)
    let first = try store.importScript(from: writeFixture("// @name A\n"))
    let second = try store.importScript(from: writeFixture("// @name B\n"))
    defaults.set(first.id, forKey: "common.apiSource")

    store.setEnabled(first.id, enabled: false)

    XCTAssertEqual(defaults.string(forKey: "common.apiSource"), second.id)
  }

  func testMigrateActiveSourcePicksFirstEnabledOnce() throws {
    let defaults = makeDefaults()
    let store = makeStore(defaults: defaults)
    let first = try store.importScript(from: writeFixture("// @name A\n"))
    let second = try store.importScript(from: writeFixture("// @name B\n"))
    store.setEnabled(first.id, enabled: false)

    store.migrateActiveSource(settings: defaults)
    XCTAssertEqual(defaults.string(forKey: "common.apiSource"), second.id)

    // 一次迁移：已有键不再覆盖
    defaults.set("manual", forKey: "common.apiSource")
    store.migrateActiveSource(settings: defaults)
    XCTAssertEqual(defaults.string(forKey: "common.apiSource"), "manual")
  }

  func testMigrateActiveSourceBundledOnlyMapsToDefault() throws {
    let defaults = makeDefaults()
    let store = makeStore(defaults: defaults)
    try store.installBundledDefault("// bundled\n", name: "内置")
    store.migrateActiveSource(settings: defaults)
    XCTAssertEqual(defaults.string(forKey: "common.apiSource"), "default")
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

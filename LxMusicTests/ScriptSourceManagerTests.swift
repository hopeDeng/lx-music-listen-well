import XCTest
@testable import LxMusic

@MainActor
final class ScriptSourceManagerTests: XCTestCase {
  private var preload: String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/user-api-preload.js")
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  private let script = """
  const { EVENT_NAMES, on, send } = globalThis.lx
  on(EVENT_NAMES.request, async ({ action }) => {
    if (action !== 'musicUrl') throw new Error('unsupported action')
    return 'https://cdn.example.com/song.mp3'
  })
  send(EVENT_NAMES.inited, {
    sources: {
      kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k', 'flac', 'flac24bit'] }
    }
  })
  """

  private func makeManager() throws -> ScriptSourceManager {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ScriptStore(directory: directory)
    try store.installBundledDefault(script, name: "测试音源")
    return ScriptSourceManager(
      scriptStore: store,
      httpClient: HTTPClient(),
      preloadScript: preload,
      bundledScript: nil
    )
  }

  func testLoadExposesCapabilities() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    XCTAssertNil(manager.scriptError)
    XCTAssertEqual(manager.scriptName, "测试音源")
    XCTAssertTrue(manager.supports("kw"))
    XCTAssertFalse(manager.supports("tx"))
    XCTAssertEqual(manager.quality(for: "kw"), "320k")
  }

  func testQualityUsesSongAvailableQuality() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "songmid": .string("1"),
        "_qualitys": .object(["flac": .object(["size": .string("30M")])]),
      ]
    )
    XCTAssertEqual(manager.quality(for: song), "flac")
  }

  func testQualityPrefers320kWhenAvailable() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "songmid": .string("1"),
        "_qualitys": .object([
          "320k": .object([:]),
          "flac": .object([:]),
        ]),
      ]
    )
    XCTAssertEqual(manager.quality(for: song), "320k")
  }

  func testQualityNilWhenSongHasNoSupportedQuality() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "songmid": .string("1"),
        "_qualitys": .object(["ape": .object([:])]),
      ]
    )
    XCTAssertNil(manager.quality(for: song))
  }

  func testQualityFallsBackWithoutSongQualityInfo() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(id: "1", name: "song", singer: "artist", source: "kw")
    XCTAssertEqual(manager.quality(for: song), "320k")
  }

  func testSelectQualityHonorsPreference() {
    XCTAssertEqual(
      ScriptSourceManager.selectQuality(
        supported: ["128k", "320k", "flac"],
        available: nil,
        preferred: "flac"
      ),
      "flac"
    )
  }

  func testSelectQualityFallsBackWhenPreferenceUnavailable() {
    XCTAssertEqual(
      ScriptSourceManager.selectQuality(
        supported: ["128k", "320k"],
        available: nil,
        preferred: "flac"
      ),
      "320k"
    )
  }

  func testQualityNilForUnsupportedSource() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(id: "1", name: "song", singer: "artist", source: "tx")
    XCTAssertNil(manager.quality(for: song))
  }

  func testMusicURL() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: ["songmid": .string("1")]
    )
    let url = try await manager.musicURL(for: song)
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/song.mp3")
  }

  func testMusicURLFailsWhenNoQualityAvailable() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "songmid": .string("1"),
        "_qualitys": .object(["ape": .object([:])]),
      ]
    )
    do {
      _ = try await manager.musicURL(for: song)
      XCTFail("expected failure")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .qualityUnavailable)
    }
  }

  func testMusicURLBeforeLoadFails() async throws {
    let manager = try makeManager()
    let song = MusicInfo(id: "1", name: "song", singer: "artist", source: "kw")
    do {
      _ = try await manager.musicURL(for: song)
      XCTFail("expected failure")
    } catch {
      XCTAssertNotNil(error as? SourceRuntimeError)
    }
  }

  func testUnsupportedSourceFails() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(id: "1", name: "song", singer: "artist", source: "tx")
    do {
      _ = try await manager.musicURL(for: song)
      XCTFail("expected failure")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .sourceUnsupported("tx"))
    }
  }

  func testFallsBackToNextSourceWhenFirstFails() async throws {
    let fixture = try makeStoreWithScripts([
      ("失败音源", sourceScript(name: "失败音源", url: nil, fails: true)),
      ("成功音源", sourceScript(name: "成功音源", url: "https://cdn.example.com/second.mp3", fails: false)),
    ])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()

    XCTAssertNil(manager.scriptError)
    XCTAssertEqual(manager.loadedSourceNames, ["失败音源", "成功音源"])
    let url = try await manager.musicURL(for: song())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/second.mp3")
  }

  func testSkipsDisabledSource() async throws {
    let fixture = try makeStoreWithScripts([
      ("失败音源", sourceScript(name: "失败音源", url: nil, fails: true)),
      ("成功音源", sourceScript(name: "成功音源", url: "https://cdn.example.com/second.mp3", fails: false)),
    ])
    fixture.store.setEnabled(fixture.metas[0].id, enabled: false)
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()

    XCTAssertEqual(manager.loadedSourceNames, ["成功音源"])
    let url = try await manager.musicURL(for: song())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/second.mp3")
  }

  func testEnabledOrderDeterminesFirstChoice() async throws {
    let fixture = try makeStoreWithScripts([
      ("音源A", sourceScript(name: "音源A", url: "https://cdn.example.com/a.mp3", fails: false)),
      ("音源B", sourceScript(name: "音源B", url: "https://cdn.example.com/b.mp3", fails: false)),
    ])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()
    var url = try await manager.musicURL(for: song())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/a.mp3")

    fixture.store.move(fromOffsets: IndexSet(integer: 1), toOffset: 0)
    await manager.loadScript()
    url = try await manager.musicURL(for: song())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/b.mp3")
  }

  func testLoadReportsFailedSourceNames() async throws {
    let fixture = try makeStoreWithScripts([
      ("坏音源", "// @name 坏音源\nthrow new Error('broken script')"),
      ("好音源", sourceScript(name: "好音源", url: "https://cdn.example.com/good.mp3", fails: false)),
    ])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()

    XCTAssertNil(manager.scriptError)
    XCTAssertEqual(manager.loadedSourceNames, ["好音源"])
    XCTAssertEqual(manager.failedSourceNames, ["坏音源"])
  }

  private func song() -> MusicInfo {
    MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: ["songmid": .string("1")]
    )
  }

  private func sourceScript(name: String, url: String?, fails: Bool) -> String {
    let body = fails ? "throw new Error('musicUrl failed')" : "return '\(url ?? "")'"
    return """
    // @name \(name)
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      \(body)
    })
    send(EVENT_NAMES.inited, {
      sources: {
        kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k'] }
      }
    })
    """
  }

  private func makeStoreWithScripts(
    _ scripts: [(name: String, content: String)]
  ) throws -> (store: ScriptStore, metas: [ScriptMeta], directory: URL) {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let store = ScriptStore(directory: directory.appendingPathComponent("store", isDirectory: true))
    var metas: [ScriptMeta] = []
    for item in scripts {
      let url = directory.appendingPathComponent("\(UUID().uuidString).js")
      try item.content.write(to: url, atomically: true, encoding: .utf8)
      metas.append(try store.importScript(from: url))
    }
    return (store, metas, directory)
  }

  private func makeManager(store: ScriptStore) -> ScriptSourceManager {
    ScriptSourceManager(
      scriptStore: store,
      httpClient: HTTPClient(),
      preloadScript: preload,
      bundledScript: nil,
      defaults: UserDefaults(suiteName: UUID().uuidString)!
    )
  }
}

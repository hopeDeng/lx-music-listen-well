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

  private func makeManager(
    defaults: UserDefaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
  ) throws -> ScriptSourceManager {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ScriptStore(directory: directory)
    try store.installBundledDefault(script, name: "测试音源")
    return ScriptSourceManager(
      scriptStore: store,
      httpClient: HTTPClient(),
      preloadScript: preload,
      bundledScript: nil,
      defaults: defaults
    )
  }

  func testLoadExposesCapabilities() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    XCTAssertNil(manager.scriptError)
    XCTAssertEqual(manager.scriptName, "测试音源")
    XCTAssertTrue(manager.supports("kw"))
    XCTAssertFalse(manager.supports("tx"))
    XCTAssertEqual(manager.quality(for: "kw"), "128k") // Android 默认 player.playQuality=128k
  }

  func testQualityRespectsSelectedSetting() async throws {
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    defaults.set("flac", forKey: "player.playQuality")
    let manager = try makeManager(defaults: defaults)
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

  func testQualityPrefers320kWhenSelected() async throws {
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    defaults.set("320k", forKey: "player.playQuality")
    let manager = try makeManager(defaults: defaults)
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

  func testQualityDowngradesWhenSongLacksSelected() async throws {
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    defaults.set("flac", forKey: "player.playQuality")
    let manager = try makeManager(defaults: defaults)
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "songmid": .string("1"),
        "_qualitys": .object(["320k": .object([:])]),
      ]
    )
    XCTAssertEqual(manager.quality(for: song), "320k")
  }

  func testQualityFallsBackTo128kWhenSongLacksChainQualities() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "songmid": .string("1"),
        "_qualitys": .object(["ape": .object([:])]),
      ]
    )
    XCTAssertEqual(manager.quality(for: song), "128k")
  }

  func testQualityFallsBackWithoutSongQualityInfo() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(id: "1", name: "song", singer: "artist", source: "kw")
    XCTAssertEqual(manager.quality(for: song), "128k")
  }

  func testAutoTreatedAsFlac24bitStart() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    manager.updateQuality("auto")
    XCTAssertEqual(manager.quality(for: "kw"), "flac24bit")
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: ["_qualitys": .object(["320k": .object([:])])]
    )
    XCTAssertEqual(manager.quality(for: song), "320k")
  }

  func testLegacyQualityKeyMigratedOnce() throws {
    let suite = "ScriptSourceManagerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set("flac", forKey: "playback.quality")

    let manager = try makeManager(defaults: defaults)
    XCTAssertEqual(manager.preferredQuality, "flac")
    XCTAssertEqual(defaults.string(forKey: "player.playQuality"), "flac")
    XCTAssertNil(defaults.object(forKey: "playback.quality"))
  }

  func testTypesCompatMapsApeToFlac() async throws {
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    defaults.set("flac", forKey: "player.playQuality")
    let manager = try makeManager(defaults: defaults)
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "_types": .object([
          "ape": .object(["size": .string("30M")]),
          "320k": .object(["size": .string("8M")]),
        ]),
      ]
    )
    XCTAssertEqual(manager.quality(for: song), "flac")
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

  func testMusicURLRequestsDowngradedQuality() async throws {
    let defaults = UserDefaults(suiteName: UUID().uuidString)!
    defaults.set("flac", forKey: "player.playQuality")
    let fixture = try makeStoreWithScripts([("音质回声", qualityEchoScript)])
    let manager = makeManager(store: fixture.store, defaults: defaults)
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "songmid": .string("1"),
        "_qualitys": .object(["320k": .object([:])]),
      ]
    )
    let url = try await manager.musicURL(for: song)
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/320k.mp3")
  }

  func testMusicURLFallsBackTo128kWhenSongLacksChainQualities() async throws {
    let fixture = try makeStoreWithScripts([("音质回声", qualityEchoScript)])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "songmid": .string("1"),
        "_qualitys": .object(["ape": .object([:])]),
      ]
    )
    let url = try await manager.musicURL(for: song)
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/128k.mp3")
  }

  func testMusicURLRetriesHigherQualityWhenAACReturned() async throws {
    let fixture = try makeStoreWithScripts([("AAC 重试", aacRetryScript())])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()
    let url = try await manager.musicURL(for: songWithOnly128k())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/320k.mp3")
    XCTAssertEqual(manager.preferredQuality, "128k")
  }

  func testMusicURLContinuesAfterHigherQualityRequestFails() async throws {
    let fixture = try makeStoreWithScripts([("AAC 重试", aacRetryScript(failAt: ["320k"]))])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()
    let url = try await manager.musicURL(for: songWithOnly128k())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/flac.mp3")
  }

  func testMusicURLThrowsQualityUnavailableWhenAllHigherQualitiesReturnAAC() async throws {
    let fixture = try makeStoreWithScripts([("全 AAC", allAACScript)])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()
    do {
      _ = try await manager.musicURL(for: songWithOnly128k())
      XCTFail("expected failure")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .qualityUnavailable)
    }
  }

  func testMusicURLDoesNotRetryM4A() async throws {
    let fixture = try makeStoreWithScripts([("M4A", m4aScript)])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()
    let url = try await manager.musicURL(for: songWithOnly128k())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/128k.m4a")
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

  /// S6-T5 单选激活：激活源请求失败不再回退其它脚本。
  func testActiveSourceFailureDoesNotFallBack() async throws {
    let fixture = try makeStoreWithScripts([
      ("失败音源", sourceScript(name: "失败音源", url: nil, fails: true)),
      ("成功音源", sourceScript(name: "成功音源", url: "https://cdn.example.com/second.mp3", fails: false)),
    ])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()

    // 迁移取首个 enabled（失败音源）为激活源；加载成功但请求失败不回退。
    XCTAssertEqual(manager.loadedSourceNames, ["失败音源"])
    do {
      _ = try await manager.musicURL(for: song())
      XCTFail("expected failure")
    } catch {
      XCTAssertNotNil(error as? SourceRuntimeError)
    }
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

  /// S6-T5 单选激活：列表排序不再影响激活源（apiSource 键决定）。
  func testReorderDoesNotChangeActiveSource() async throws {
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
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/a.mp3")
  }

  /// S6-T5：激活源加载失败时暴露 errorMessage，不静默回退其它脚本。
  func testLoadReportsFailedSourceNames() async throws {
    let fixture = try makeStoreWithScripts([
      ("坏音源", "// @name 坏音源\nthrow new Error('broken script')"),
      ("好音源", sourceScript(name: "好音源", url: "https://cdn.example.com/good.mp3", fails: false)),
    ])
    let manager = makeManager(store: fixture.store)
    await manager.loadScript()

    XCTAssertNotNil(manager.scriptError)
    XCTAssertEqual(manager.loadedSourceNames, [])
    XCTAssertEqual(manager.failedSourceNames, ["坏音源"])
  }

  func testCandidatesExposeScriptVersionAsCacheToken() async throws {
    let fixture = try makeStoreWithScripts([
      ("音源A", sourceScript(name: "音源A", url: "https://cdn.example.com/a.mp3", fails: false)),
    ])
    let manager = makeManager(store: fixture.store)

    await manager.loadScript()

    XCTAssertEqual(manager.sourceCandidates.first?.cacheToken, fixture.metas[0].version)
  }

  func testLoadExposesCandidatesWithActiveSourceFirst() async throws {
    let defaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
    let fixture = try makeStoreWithScripts([
      ("音源A", sourceScript(name: "音源A", url: "https://cdn.example.com/a.mp3", fails: false)),
      ("音源B", sourceScript(name: "音源B", url: "https://cdn.example.com/b.mp3", fails: false)),
      ("音源C", sourceScript(name: "音源C", url: "https://cdn.example.com/c.mp3", fails: false)),
    ])
    defaults.set(fixture.metas[1].id, forKey: ScriptStore.apiSourceKey)
    let manager = makeManager(store: fixture.store, defaults: defaults)

    await manager.loadScript()

    XCTAssertEqual(manager.sourceCandidates.map(\.id), [
      fixture.metas[1].id, fixture.metas[0].id, fixture.metas[2].id,
    ])
    XCTAssertEqual(manager.sourceCandidates.map(\.name), ["音源B", "音源A", "音源C"])
  }

  func testLoadExcludesDisabledSourcesFromCandidates() async throws {
    let defaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
    let fixture = try makeStoreWithScripts([
      ("音源A", sourceScript(name: "音源A", url: "https://cdn.example.com/a.mp3", fails: false)),
      ("音源B", sourceScript(name: "音源B", url: "https://cdn.example.com/b.mp3", fails: false)),
      ("音源C", sourceScript(name: "音源C", url: "https://cdn.example.com/c.mp3", fails: false)),
    ])
    fixture.store.setEnabled(fixture.metas[0].id, enabled: false)
    fixture.store.setEnabled(fixture.metas[2].id, enabled: false)
    defaults.set(fixture.metas[1].id, forKey: ScriptStore.apiSourceKey)
    let manager = makeManager(store: fixture.store, defaults: defaults)

    await manager.loadScript()

    XCTAssertEqual(manager.sourceCandidates.map(\.id), [fixture.metas[1].id])
    XCTAssertEqual(manager.sourceCandidates.map(\.name), ["音源B"])
  }

  func testLoadUsesFirstEnabledWhenActiveIsDisabled() async throws {
    let defaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
    let fixture = try makeStoreWithScripts([
      ("音源A", sourceScript(name: "音源A", url: "https://cdn.example.com/a.mp3", fails: false)),
      ("音源B", sourceScript(name: "音源B", url: "https://cdn.example.com/b.mp3", fails: false)),
    ])
    fixture.store.setEnabled(fixture.metas[0].id, enabled: false)
    defaults.set(fixture.metas[0].id, forKey: ScriptStore.apiSourceKey)
    let manager = makeManager(store: fixture.store, defaults: defaults)

    await manager.loadScript()

    XCTAssertEqual(manager.loadedSourceNames, ["音源B"])
    XCTAssertEqual(manager.sourceCandidates.map(\.id), [fixture.metas[1].id])
  }

  func testLoadFallsBackToBundledWhenAllUserScriptsDisabled() async throws {
    let defaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
    let fixture = try makeStoreWithScripts([
      ("音源A", sourceScript(name: "音源A", url: "https://cdn.example.com/a.mp3", fails: false)),
    ])
    try fixture.store.installBundledDefault(script, name: "内置音源")
    fixture.store.setEnabled(fixture.metas[0].id, enabled: false)
    defaults.set(fixture.metas[0].id, forKey: ScriptStore.apiSourceKey)
    let manager = makeManager(store: fixture.store, defaults: defaults)

    await manager.loadScript()

    XCTAssertEqual(manager.loadedSourceNames, ["内置音源"])
    XCTAssertEqual(manager.sourceCandidates.map(\.id), [ScriptSourceManager.bundledScriptID])
  }

  func testLoadIncludesBundledDefaultWhenActiveIsUserScript() async throws {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let store = ScriptStore(directory: directory.appendingPathComponent("store", isDirectory: true))
    let customURL = directory.appendingPathComponent("custom.js")
    try sourceScript(
      name: "自定义源", url: "https://cdn.example.com/custom.mp3", fails: false
    ).write(to: customURL, atomically: true, encoding: .utf8)
    let custom = try store.importScript(from: customURL)
    let defaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
    defaults.set(custom.id, forKey: ScriptStore.apiSourceKey)
    let manager = ScriptSourceManager(
      scriptStore: store,
      httpClient: HTTPClient(),
      preloadScript: preload,
      bundledScript: script,
      defaults: defaults
    )

    await manager.loadScript()

    XCTAssertEqual(manager.sourceCandidates.map(\.id), [
      custom.id, ScriptSourceManager.bundledScriptID,
    ])
    XCTAssertFalse(manager.sourceCandidates.isEmpty)
  }

  func testMusicURLUsesRequestedSourceID() async throws {
    let defaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
    let fixture = try makeStoreWithScripts([
      ("音源A", sourceScript(name: "音源A", url: "https://cdn.example.com/a.mp3", fails: false)),
      ("音源B", sourceScript(name: "音源B", url: "https://cdn.example.com/b.mp3", fails: false)),
    ])
    defaults.set(fixture.metas[1].id, forKey: ScriptStore.apiSourceKey)
    let manager = makeManager(store: fixture.store, defaults: defaults)
    await manager.loadScript()

    let url = try await manager.musicURL(for: song(), sourceID: fixture.metas[0].id)

    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/a.mp3")
  }

  func testRawLyricUsesRequestedSourceID() async throws {
    let defaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
    let fixture = try makeStoreWithScripts([
      ("音源A", lyricScript(name: "音源A", lyric: "[00:00.00]A")),
      ("音源B", lyricScript(name: "音源B", lyric: "[00:00.00]B")),
    ])
    defaults.set(fixture.metas[1].id, forKey: ScriptStore.apiSourceKey)
    let manager = makeManager(store: fixture.store, defaults: defaults)
    await manager.loadScript()

    let payload = try await manager.rawLyric(for: localSong(), sourceID: fixture.metas[0].id)

    XCTAssertEqual(payload.lyric, "[00:00.00]A")
  }

  func testPicURLUsesRequestedSourceID() async throws {
    let defaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
    let fixture = try makeStoreWithScripts([
      ("音源A", picScript(name: "音源A", url: "https://cdn.example.com/a.jpg")),
      ("音源B", picScript(name: "音源B", url: "https://cdn.example.com/b.jpg")),
    ])
    defaults.set(fixture.metas[1].id, forKey: ScriptStore.apiSourceKey)
    let manager = makeManager(store: fixture.store, defaults: defaults)
    await manager.loadScript()

    let url = await manager.picURL(for: localSong(), sourceID: fixture.metas[0].id)

    XCTAssertEqual(url?.absoluteString, "https://cdn.example.com/a.jpg")
  }

  private func song() -> MusicInfo {
    MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: ["songmid": .string("1")]
    )
  }

  private func songWithOnly128k() -> MusicInfo {
    MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: [
        "songmid": .string("1"),
        "_qualitys": .object(["128k": .object([:])]),
      ]
    )
  }

  private func localSong() -> MusicInfo {
    MusicInfo(
      id: "1", name: "song", singer: "artist", source: "local",
      meta: ["fileName": .string("1.mp3")]
    )
  }

  private func lyricScript(name: String, lyric: String) -> String {
    """
    // @name \(name)
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action }) => {
      if (action !== 'lyric') throw new Error('unsupported action')
      return { lyric: '\(lyric)' }
    })
    send(EVENT_NAMES.inited, {
      sources: {
        local: { type: 'music', actions: ['lyric'], qualitys: [] }
      }
    })
    """
  }

  private func picScript(name: String, url: String) -> String {
    """
    // @name \(name)
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action }) => {
      if (action !== 'pic') throw new Error('unsupported action')
      return '\(url)'
    })
    send(EVENT_NAMES.inited, {
      sources: {
        local: { type: 'music', actions: ['pic'], qualitys: [] }
      }
    })
    """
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

  private func makeManager(
    store: ScriptStore,
    defaults: UserDefaults = UserDefaults(suiteName: "ScriptSourceManagerTests.\(UUID().uuidString)")!
  ) -> ScriptSourceManager {
    ScriptSourceManager(
      scriptStore: store,
      httpClient: HTTPClient(),
      preloadScript: preload,
      bundledScript: nil,
      defaults: defaults
    )
  }

  private func aacRetryScript(failAt: [String] = []) -> String {
    let failList = failAt.map { "'\($0)'" }.joined(separator: ",")
    return """
    // @name AAC 重试
    const { EVENT_NAMES, on, send } = globalThis.lx
    const failQualities = [\(failList)]
    on(EVENT_NAMES.request, async ({ action, info }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      if (failQualities.includes(info.type)) throw new Error('quality failed')
      const ext = info.type === '128k' ? 'aac' : 'mp3'
      return 'https://cdn.example.com/' + info.type + '.' + ext
    })
    send(EVENT_NAMES.inited, {
      sources: {
        kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k', 'flac', 'flac24bit'] }
      }
    })
    """
  }

  private var allAACScript: String {
    """
    // @name 全 AAC
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action, info }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      return 'https://cdn.example.com/' + info.type + '.aac'
    })
    send(EVENT_NAMES.inited, {
      sources: {
        kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k', 'flac', 'flac24bit'] }
      }
    })
    """
  }

  private var m4aScript: String {
    """
    // @name M4A
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      return 'https://cdn.example.com/128k.m4a'
    })
    send(EVENT_NAMES.inited, {
      sources: {
        kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k', 'flac', 'flac24bit'] }
      }
    })
    """
  }

  /// 请求 URL 回显所请求音质（info.type），用于断言降级链结果。
  private var qualityEchoScript: String {
    """
    // @name 音质回声
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action, info }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      return 'https://cdn.example.com/' + info.type + '.mp3'
    })
    send(EVENT_NAMES.inited, {
      sources: {
        kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k', 'flac', 'flac24bit'] }
      }
    })
    """
  }
}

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
    XCTAssertEqual(manager.quality(for: "kw"), "128k")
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

  func testQualityPrefers128kWhenAvailable() async throws {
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
    XCTAssertEqual(manager.quality(for: song), "128k")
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
}

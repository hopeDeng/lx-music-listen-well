import XCTest
@testable import LxMusic

/// S6-T5 单选激活：common.apiSource 决定唯一加载源（"default"/""→bundled-default；
/// user_api id→仅该脚本）；加载失败暴露 errorMessage，不再多源回退。
/// enabled 参与候选与激活回退；停用的激活源会同步切换到首个启用源或默认音源。
@MainActor
final class ScriptSourceActivationTests: XCTestCase {
  private var preload: String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/user-api-preload.js")
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  private func sourceScript(name: String, url: String) -> String {
    """
    // @name \(name)
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      return '\(url)'
    })
    send(EVENT_NAMES.inited, {
      sources: {
        kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k'] }
      }
    })
    """
  }

  private func makeFixture(
    userScripts: [(name: String, url: String)] = [],
    bundled: Bool = true
  ) throws -> (store: ScriptStore, manager: ScriptSourceManager, defaults: UserDefaults, metas: [ScriptMeta]) {
    let suite = "ScriptSourceActivationTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ScriptStore(directory: directory, defaults: defaults)
    if bundled {
      try store.installBundledDefault(
        sourceScript(name: "内置音源", url: "https://cdn.example.com/bundled.mp3"),
        name: "内置音源"
      )
    }
    var metas: [ScriptMeta] = []
    for item in userScripts {
      let file = directory.appendingPathComponent("\(UUID().uuidString).js")
      try sourceScript(name: item.name, url: item.url)
        .write(to: file, atomically: true, encoding: .utf8)
      metas.append(try store.importScript(from: file))
    }
    let manager = ScriptSourceManager(
      scriptStore: store,
      httpClient: HTTPClient(),
      preloadScript: preload,
      bundledScript: nil,
      defaults: defaults
    )
    return (store, manager, defaults, metas)
  }

  private func song() -> MusicInfo {
    MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: ["songmid": .string("1")]
    )
  }

  func testDefaultApiSourceLoadsOnlyBundled() async throws {
    let fixture = try makeFixture(userScripts: [
      (name: "用户A", url: "https://cdn.example.com/a.mp3"),
    ])
    fixture.defaults.set("default", forKey: "common.apiSource")
    await fixture.manager.loadScript()

    XCTAssertNil(fixture.manager.scriptError)
    XCTAssertEqual(fixture.manager.loadedSourceNames, ["内置音源"])
    XCTAssertFalse(fixture.manager.hasUserScript)
    let url = try await fixture.manager.musicURL(for: song())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/bundled.mp3")
  }

  func testEmptyApiSourceTreatedAsDefault() async throws {
    let fixture = try makeFixture(userScripts: [
      (name: "用户A", url: "https://cdn.example.com/a.mp3"),
    ])
    fixture.defaults.set("", forKey: "common.apiSource")
    await fixture.manager.loadScript()
    XCTAssertEqual(fixture.manager.loadedSourceNames, ["内置音源"])
  }

  func testApiSourceIDLoadsOnlyThatScript() async throws {
    let fixture = try makeFixture(userScripts: [
      (name: "用户A", url: "https://cdn.example.com/a.mp3"),
      (name: "用户B", url: "https://cdn.example.com/b.mp3"),
    ])
    fixture.defaults.set(fixture.metas[1].id, forKey: "common.apiSource")
    await fixture.manager.loadScript()

    XCTAssertNil(fixture.manager.scriptError)
    XCTAssertEqual(fixture.manager.loadedSourceNames, ["用户B"])
    XCTAssertTrue(fixture.manager.hasUserScript)
    let url = try await fixture.manager.musicURL(for: song())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/b.mp3")
  }

  func testDisabledActiveSourceFallsBackToFirstEnabled() async throws {
    let fixture = try makeFixture(userScripts: [
      (name: "用户A", url: "https://cdn.example.com/a.mp3"),
      (name: "用户B", url: "https://cdn.example.com/b.mp3"),
    ])
    fixture.defaults.set(fixture.metas[0].id, forKey: "common.apiSource")
    fixture.store.setEnabled(fixture.metas[0].id, enabled: false)
    await fixture.manager.loadScript()

    XCTAssertEqual(fixture.manager.loadedSourceNames, ["用户B"])
    XCTAssertEqual(fixture.defaults.string(forKey: "common.apiSource"), fixture.metas[1].id)
    let url = try await fixture.manager.musicURL(for: song())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/b.mp3")
  }

  func testUnknownApiSourceFallsBackToBundled() async throws {
    let fixture = try makeFixture(userScripts: [
      (name: "用户A", url: "https://cdn.example.com/a.mp3"),
    ])
    fixture.defaults.set("user_api_999_0", forKey: "common.apiSource")
    await fixture.manager.loadScript()

    XCTAssertNil(fixture.manager.scriptError)
    XCTAssertEqual(fixture.manager.loadedSourceNames, ["内置音源"])
  }

  func testActiveLoadFailureExposesErrorWithoutFallback() async throws {
    let fixture = try makeFixture(userScripts: [
      (name: "好音源", url: "https://cdn.example.com/good.mp3"),
    ])
    let brokenFile = fixture.store.directoryURL.appendingPathComponent("broken.js")
    try "// @name 坏音源\nthrow new Error('broken script')\n"
      .write(to: brokenFile, atomically: true, encoding: .utf8)
    let broken = try fixture.store.importScript(from: brokenFile)
    fixture.defaults.set(broken.id, forKey: "common.apiSource")
    await fixture.manager.loadScript()

    XCTAssertNotNil(fixture.manager.scriptError)
    XCTAssertTrue(fixture.manager.scriptError?.contains("坏音源") == true)
    XCTAssertEqual(fixture.manager.loadedSourceNames, [])
    XCTAssertEqual(fixture.manager.failedSourceNames, ["坏音源"])
    do {
      _ = try await fixture.manager.musicURL(for: song())
      XCTFail("expected failure")
    } catch {
      XCTAssertNotNil(error as? SourceRuntimeError)
    }
  }

  func testLegacyMultiEnabledMigratesToFirstEnabledID() async throws {
    let fixture = try makeFixture(
      userScripts: [
        (name: "用户A", url: "https://cdn.example.com/a.mp3"),
        (name: "用户B", url: "https://cdn.example.com/b.mp3"),
      ],
      bundled: false
    )
    XCTAssertNil(fixture.defaults.object(forKey: "common.apiSource"))
    await fixture.manager.loadScript()

    XCTAssertEqual(fixture.defaults.string(forKey: "common.apiSource"), fixture.metas[0].id)
    XCTAssertEqual(fixture.manager.loadedSourceNames, ["用户A"])
    let url = try await fixture.manager.musicURL(for: song())
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/a.mp3")
  }
}
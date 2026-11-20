import XCTest
@testable import LxMusic

/// S6-T2 pic action provider：合法 https 返回 URL；非 https / 超 2048 / 无 pic action → nil（回退 song.picUrl）。
/// 复用 ScriptSourceManagerTests 装配方式：真实 SourceRuntime + preload 文件 + 测试脚本注入。
/// preload supportActions 仅 local 源支持 pic（user-api-preload.js:179-187）。
@MainActor
final class ScriptSourcePicTests: XCTestCase {
  private var preload: String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/user-api-preload.js")
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  private func makeManager(script: String) throws -> ScriptSourceManager {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ScriptStore(directory: directory)
    try store.installBundledDefault(script, name: "pic 测试音源")
    return ScriptSourceManager(
      scriptStore: store,
      httpClient: HTTPClient(),
      preloadScript: preload,
      bundledScript: nil,
      defaults: UserDefaults(suiteName: "ScriptSourcePicTests.\(UUID().uuidString)")!
    )
  }

  private func picScript(response: String) -> String {
    """
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action }) => {
      if (action !== 'pic') throw new Error('unsupported action')
      return '\(response)'
    })
    send(EVENT_NAMES.inited, {
      sources: {
        local: { type: 'music', actions: ['musicUrl', 'lyric', 'pic'], qualitys: [] }
      }
    })
    """
  }

  private func song(source: String = "local") -> MusicInfo {
    MusicInfo(
      id: "1", name: "song", singer: "artist", source: source,
      picUrl: "https://fallback.example.com/cover.jpg"
    )
  }

  func testPicURLReturnsValidHTTPSURL() async throws {
    let manager = try makeManager(script: picScript(response: "https://cdn.example.com/cover.jpg"))
    await manager.loadScript()
    XCTAssertNil(manager.scriptError)
    let url = await manager.picURL(for: song())
    XCTAssertEqual(url?.absoluteString, "https://cdn.example.com/cover.jpg")
  }

  func testPicURLRejectsNonHTTPS() async throws {
    let manager = try makeManager(script: picScript(response: "ftp://cdn.example.com/cover.jpg"))
    await manager.loadScript()
    XCTAssertNil(manager.scriptError)
    let url = await manager.picURL(for: song())
    XCTAssertNil(url)
  }

  func testPicURLRejectsOverlongString() async throws {
    let longURL = "https://cdn.example.com/" + String(repeating: "a", count: 2048)
    let manager = try makeManager(script: picScript(response: longURL))
    await manager.loadScript()
    XCTAssertNil(manager.scriptError)
    let url = await manager.picURL(for: song())
    XCTAssertNil(url)
  }

  func testPicURLNilWhenScriptLacksPicAction() async throws {
    let script = """
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      return 'https://cdn.example.com/song.mp3'
    })
    send(EVENT_NAMES.inited, {
      sources: {
        kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k'] }
      }
    })
    """
    let manager = try makeManager(script: script)
    await manager.loadScript()
    XCTAssertNil(manager.scriptError)
    let url = await manager.picURL(for: song(source: "kw"))
    XCTAssertNil(url)
  }
}
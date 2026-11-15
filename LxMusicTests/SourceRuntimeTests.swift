import XCTest
@testable import LxMusic

final class SourceRuntimeTests: XCTestCase {
  private var preload: String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/user-api-preload.js")
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  private var meta: ScriptMeta {
    ScriptMeta(
      id: "test",
      name: "Test Source",
      description: "",
      version: "1.0.0",
      author: "",
      homepage: "",
      fileName: "test.js"
    )
  }

  func testLoadsScriptAndReceivesInit() async throws {
    let script = """
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, () => 'https://example.com/audio.mp3')
    send(EVENT_NAMES.inited, {
      sources: {
        kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] }
      }
    })
    """
    let runtime = SourceRuntime()
    let info = try await runtime.load(script: script, meta: meta, preload: preload)
    XCTAssertEqual(info.sources["kw"]?.actions, ["musicUrl"])
    XCTAssertEqual(info.sources["kw"]?.qualitys, ["128k"])
  }

  func testInvalidScriptFails() async {
    let runtime = SourceRuntime()
    do {
      _ = try await runtime.load(script: "this is not javascript {{{", meta: meta, preload: preload)
      XCTFail("expected failure")
    } catch {
      XCTAssertTrue(error is SourceRuntimeError)
    }
  }

  func testMissingPreloadFails() async {
    let runtime = SourceRuntime()
    do {
      _ = try await runtime.load(script: "", meta: meta, preload: "")
      XCTFail("expected failure")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .preloadMissing)
    }
  }
}

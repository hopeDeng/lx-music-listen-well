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

  func testBundledDefaultScriptInitializes() async throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    let script = try String(
      contentsOf: root.appendingPathComponent("LxMusic/Resources/default-source.js"),
      encoding: .utf8
    )
    let runtime = SourceRuntime()
    let info = try await runtime.load(
      script: script,
      meta: ScriptMeta(
        id: "bundled-default",
        name: "内置音源",
        description: "",
        version: "",
        author: "",
        homepage: "",
        fileName: "bundled-default.js"
      ),
      preload: preload
    )
    XCTAssertEqual(info.sources["kw"]?.actions, ["musicUrl"])
    XCTAssertEqual(Set(info.sources.keys), Set(["kw", "kg", "tx", "wy", "mg"]))
  }

  func testMusicURLUsesScriptRequest() async throws {
    MockURLProtocol.handler = { request in
      let body = "{\"url\":\"https://cdn.example.com/song.mp3\"}"
      let response = HTTPURLResponse(
        url: request.url!,
        statusCode: 200,
        httpVersion: nil,
        headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data(body.utf8))
    }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockURLProtocol.self]
    let http = HTTPClient(session: URLSession(configuration: configuration))

    let script = """
    const { EVENT_NAMES, request, on, send } = globalThis.lx
    on(EVENT_NAMES.request, ({ source, action }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      return new Promise((resolve, reject) => {
        request('https://api.example.com/url', { method: 'get' }, (err, resp) => {
          if (err) return reject(err)
          resolve(resp.body.url)
        })
      })
    })
    send(EVENT_NAMES.inited, {
      sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } }
    })
    """

    let runtime = SourceRuntime(http: http, requestTimeout: 2, initTimeout: 2)
    _ = try await runtime.load(script: script, meta: meta, preload: preload)
    let music = MusicInfo(
      id: "1",
      name: "song",
      singer: "artist",
      source: "kw",
      interval: nil,
      meta: ["hash": .string("abc")]
    )
    let url = try await runtime.musicURL(source: "kw", musicInfo: music, quality: "128k")
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/song.mp3")
  }

  func testMusicURLTimesOut() async {
    MockURLProtocol.handler = { _ in
      let response = HTTPURLResponse(url: URL(string: "https://api.example.com")!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (response, Data("{}".utf8))
    }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockURLProtocol.self]
    let http = HTTPClient(session: URLSession(configuration: configuration))

    let script = """
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, () => new Promise(() => {}))
    send(EVENT_NAMES.inited, {
      sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } }
    })
    """

    let runtime = SourceRuntime(http: http, requestTimeout: 0.2, initTimeout: 2)
    _ = try? await runtime.load(script: script, meta: meta, preload: preload)
    let music = MusicInfo(id: "1", name: "song", singer: "artist", source: "kw", interval: nil, meta: [:])
    do {
      _ = try await runtime.musicURL(source: "kw", musicInfo: music, quality: "128k")
      XCTFail("expected timeout")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .requestTimeout)
    }
  }
}

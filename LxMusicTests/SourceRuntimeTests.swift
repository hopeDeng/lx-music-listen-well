import XCTest
@testable import LxMusic

private final class NeverCompletingHTTP: HTTPRequesting {
  private let lock = NSLock()
  private(set) var cancelCount = 0

  func request(
    url: String,
    options: [String: Any],
    completion: @escaping (Result<HTTPResponse, Error>) -> Void
  ) -> () -> Void {
    { [weak self] in
      guard let self else { return }
      self.lock.lock()
      self.cancelCount += 1
      self.lock.unlock()
    }
  }
}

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

  func testMusicURLPassesFlattenedMusicInfo() async throws {
    let script = """
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action, info }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      if (info.musicInfo.meta) throw new Error('payload should be flat')
      if (info.musicInfo.songmid !== 'abc') throw new Error('missing songmid')
      return 'https://cdn.example.com/legacy.mp3'
    })
    send(EVENT_NAMES.inited, {
      sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } }
    })
    """

    let runtime = SourceRuntime(requestTimeout: 2, initTimeout: 2)
    _ = try await runtime.load(script: script, meta: meta, preload: preload)
    let music = MusicInfo(
      id: "kw_abc",
      name: "song",
      singer: "artist",
      source: "kw",
      meta: ["songmid": .string("abc")]
    )
    let url = try await runtime.musicURL(source: "kw", musicInfo: music, quality: "128k")
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/legacy.mp3")
  }

  func testBundledDefaultScriptBuildsSongURL() async throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    let script = try String(
      contentsOf: root.appendingPathComponent("LxMusic/Resources/default-source.js"),
      encoding: .utf8
    )
    let box = LockedBox<URL?>(nil)
    MockURLProtocol.handler = { request in
      box.value = request.url
      let body = "{\"code\":0,\"data\":\"https://cdn.example.com/default.mp3\"}"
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

    let runtime = SourceRuntime(http: http, requestTimeout: 3, initTimeout: 3)
    _ = try await runtime.load(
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
    let music = MusicInfo(
      id: "kw_12345",
      name: "song",
      singer: "artist",
      source: "kw",
      meta: ["songmid": .string("12345")]
    )
    let url = try await runtime.musicURL(source: "kw", musicInfo: music, quality: "128k")
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/default.mp3")
    XCTAssertEqual(box.value?.path, "/url/kw/12345/128k")
  }

  func testLyricRequestReturnsPayload() async throws {
    let script = """
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async ({ action, info }) => {
      if (action !== 'lyric') throw new Error('unsupported action')
      if (info.type !== 'music') throw new Error('bad type')
      if (info.musicInfo.songmid !== 'abc') throw new Error('missing songmid')
      return { lyric: '[00:01.00]hello', tlyric: '[00:01.00]你好' }
    })
    send(EVENT_NAMES.inited, {
      sources: { kw: { type: 'music', actions: ['musicUrl', 'lyric'], qualitys: ['128k'] } }
    })
    """

    let runtime = SourceRuntime(requestTimeout: 2, initTimeout: 2)
    _ = try await runtime.load(script: script, meta: meta, preload: preload)
    let music = MusicInfo(
      id: "kw_abc",
      name: "song",
      singer: "artist",
      source: "kw",
      meta: ["songmid": .string("abc")]
    )
    let payload = try await runtime.lyric(source: "kw", musicInfo: music)
    XCTAssertEqual(payload.lyric, "[00:01.00]hello")
    XCTAssertEqual(payload.translation, "[00:01.00]你好")
  }

  func testLyricFailurePropagates() async throws {
    let script = """
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, async () => { throw new Error('no lyric') })
    send(EVENT_NAMES.inited, {
      sources: { kw: { type: 'music', actions: ['lyric'], qualitys: ['128k'] } }
    })
    """

    let runtime = SourceRuntime(requestTimeout: 2, initTimeout: 2)
    _ = try await runtime.load(script: script, meta: meta, preload: preload)
    let music = MusicInfo(id: "kw_abc", name: "song", singer: "artist", source: "kw")
    do {
      _ = try await runtime.lyric(source: "kw", musicInfo: music)
      XCTFail("expected failure")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .requestFailed("no lyric"))
    }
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

  func testRequestTimeoutCancelsUnderlyingHTTP() async throws {
    let http = NeverCompletingHTTP()
    let script = """
    const { EVENT_NAMES, request, on, send } = globalThis.lx
    on(EVENT_NAMES.request, () => new Promise(() => {
      request('https://api.example.com/url', { method: 'get' }, () => {})
    }))
    send(EVENT_NAMES.inited, {
      sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } }
    })
    """
    let runtime = SourceRuntime(http: http, requestTimeout: 0.2, initTimeout: 2)
    _ = try await runtime.load(script: script, meta: meta, preload: preload)
    let music = MusicInfo(id: "1", name: "song", singer: "artist", source: "kw", interval: nil, meta: [:])

    do {
      _ = try await runtime.musicURL(source: "kw", musicInfo: music, quality: "128k")
      XCTFail("expected timeout")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .requestTimeout)
    }
    XCTAssertEqual(http.cancelCount, 1)
  }
}

import XCTest
@testable import LxMusic

private let fixtureScript = """
globalThis.__lx_msdk_call__ = function (callID, source, module, method, argsJSON) {
  const args = JSON.parse(argsJSON || '[]')
  const finish = payload => globalThis.__lx_msdk_call_done__(callID, JSON.stringify(payload))
  if (method === 'echo') {
    finish({ ok: true, result: args })
  } else if (method === 'md5') {
    let payload = JSON.parse(globalThis.__lx_msdk_crypto__('md5Hex', JSON.stringify({ text: args[0] })))
    if (payload.ok) payload = { ok: true, result: payload.value }
    finish(payload)
  } else if (method === 'fetched') {
    new Promise(resolve => {
      globalThis.__fixtureResolve = resolve
      globalThis.__lx_msdk_http__(1, JSON.stringify({ url: 'https://fixture.test', method: 'GET', headers: {} }))
    }).then(response => finish({ ok: true, result: response.body }))
  } else if (method === 'hang') {
    return
  } else if (method === 'missing') {
    throw new Error('boom')
  }
}
globalThis.__lx_msdk_http_done__ = (id, json) => { globalThis.__fixtureResolve(JSON.parse(json)) }
"""

private let concurrentScript = """
globalThis.__lx_msdk_call__ = function (callID, source, module, method, argsJSON) {
  const args = JSON.parse(argsJSON || '[]')
  globalThis.__lx_msdk_http__(callID, JSON.stringify({ url: 'https://fixture.test/' + args[0], method: 'GET', headers: {} }))
}
globalThis.__lx_msdk_http_done__ = (id, json) => {
  globalThis.__lx_msdk_call_done__(id, JSON.stringify({ ok: true, result: JSON.parse(json).body }))
}
"""

private let multiHTTPScript = """
let nextHTTPID = 1000
const resolvers = new Map()
globalThis.__lx_msdk_call__ = function (callID, source, module, method, argsJSON) {
  const pending = []
  for (let index = 0; index < 2; index++) {
    const url = 'https://fixture.test/' + argsJSON + '/' + index
    pending.push(new Promise(resolve => {
      resolvers.set(nextHTTPID, resolve)
      globalThis.__lx_msdk_http__(nextHTTPID, JSON.stringify({ url: url, method: 'GET', headers: {} }))
      nextHTTPID++
    }))
  }
  Promise.all(pending).then(results => {
    globalThis.__lx_msdk_call_done__(callID, JSON.stringify({
      ok: true,
      result: results.map(result => JSON.parse(result).body)
    }))
  })
}
globalThis.__lx_msdk_http_done__ = (id, json) => {
  const resolve = resolvers.get(id)
  resolvers.delete(id)
  resolve(json)
}
"""

private final class MockHTTP: HTTPRequesting {
  private(set) var requests: [(String, [String: Any])] = []

  func request(
    url: String,
    options: [String: Any],
    completion: @escaping (Result<HTTPResponse, Error>) -> Void
  ) -> () -> Void {
    requests.append((url, options))
    completion(.success(HTTPResponse(
      statusCode: 200,
      statusMessage: "OK",
      headers: ["X-Test": "1"],
      body: "pong",
      isBinary: false
    )))
    return {}
  }
}

private final class DelayedMockHTTP: HTTPRequesting {
  func request(
    url: String,
    options: [String: Any],
    completion: @escaping (Result<HTTPResponse, Error>) -> Void
  ) -> () -> Void {
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) {
      completion(.success(HTTPResponse(
        statusCode: 200,
        statusMessage: "OK",
        headers: [:],
        body: url,
        isBinary: false
      )))
    }
    return {}
  }
}

private final class CancelTrackingHTTP: HTTPRequesting {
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

@MainActor
final class MusicSDKRuntimeTests: XCTestCase {
  private func makeRuntime(http: MockHTTP = MockHTTP(), timeout: TimeInterval = 1) throws -> MusicSDKRuntime {
    try MusicSDKRuntime(script: fixtureScript, http: http, timeout: timeout)
  }

  private func decode(_ json: String) throws -> [String: Any] {
    try XCTUnwrap(
      try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
    )
  }

  func testEchoRoundTrip() async throws {
    let runtime = try makeRuntime()
    let json = try await runtime.call(
      source: "fixture", module: "test", method: "echo", arguments: ["a", 1]
    )
    let object = try decode(json)
    XCTAssertEqual(object["ok"] as? Bool, true)
    XCTAssertEqual((object["result"] as? [Any])?.count, 2)
  }

  func testCryptoBridge() async throws {
    let runtime = try makeRuntime()
    let json = try await runtime.call(
      source: "fixture", module: "test", method: "md5", arguments: ["hello"]
    )
    let object = try decode(json)
    XCTAssertEqual(object["result"] as? String, "5d41402abc4b2a76b9719d911017c592")
  }

  func testHTTPBridge() async throws {
    let http = MockHTTP()
    let runtime = try makeRuntime(http: http)
    let json = try await runtime.call(
      source: "fixture", module: "test", method: "fetched", arguments: []
    )
    let object = try decode(json)
    XCTAssertEqual(object["result"] as? String, "pong")
    XCTAssertEqual(http.requests.count, 1)
    XCTAssertEqual(http.requests.first?.0, "https://fixture.test")
  }

  func testConcurrentCallsCompleteWithDistinctResults() async throws {
    let runtime = try MusicSDKRuntime(script: concurrentScript, http: DelayedMockHTTP(), timeout: 2)
    let values = await withTaskGroup(of: String.self) { group in
      for index in 0..<8 {
        group.addTask {
          do {
            let json = try await runtime.call(
              source: "fixture", module: "test", method: "async", arguments: [index]
            )
            let object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
            return object?["result"] as? String ?? "invalid"
          } catch {
            return "failed"
          }
        }
      }
      var values: [String] = []
      for await value in group { values.append(value) }
      return values
    }

    XCTAssertEqual(values.count, 8)
    XCTAssertEqual(Set(values).count, 8)
  }

  func testTimeout() async throws {
    let runtime = try makeRuntime(timeout: 0.1)
    do {
      _ = try await runtime.call(source: "fixture", module: "test", method: "hang", arguments: [])
      XCTFail("expected timeout")
    } catch MusicSDKRuntimeError.callTimeout {
    }
  }

  func testTimeoutCancelsPendingHTTP() async throws {
    let http = CancelTrackingHTTP()
    let runtime = try MusicSDKRuntime(script: multiHTTPScript, http: http, timeout: 0.1)
    do {
      _ = try await runtime.call(source: "fixture", module: "test", method: "async", arguments: ["a"])
      XCTFail("expected timeout")
    } catch MusicSDKRuntimeError.callTimeout {
    }
    XCTAssertEqual(http.cancelCount, 2)
  }

  func testUnknownCallIsRejected() async throws {
    let runtime = try makeRuntime()
    do {
      _ = try await runtime.call(source: "fixture", module: "test", method: "missing", arguments: [])
      XCTFail("expected javascript error")
    } catch MusicSDKRuntimeError.javascript {
    }
  }
}

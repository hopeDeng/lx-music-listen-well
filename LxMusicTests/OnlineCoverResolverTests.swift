import XCTest
@testable import LxMusic

private final class FakeCoverSDK: MusicSDKCalling {
  private(set) var calls: [(String, String, String, [Any])] = []
  var handler: (String, [Any]) throws -> String

  init(handler: @escaping (String, [Any]) throws -> String) {
    self.handler = handler
  }

  func call(source: String, module: String, method: String, arguments: [Any]) async throws -> String {
    calls.append((source, module, method, arguments))
    return try handler(source, arguments)
  }
}

private enum CoverTestError: Error {
  case failed
}

@MainActor
final class OnlineCoverResolverTests: XCTestCase {
  private func song(
    source: String,
    id: String,
    picUrl: String? = nil,
    meta: [String: JSONValue]
  ) -> MusicInfo {
    MusicInfo(
      id: id,
      name: "歌曲",
      singer: "歌手",
      source: source,
      picUrl: picUrl,
      meta: meta
    )
  }

  func testKuwoResolverCallsGetPicAndParsesURL() async {
    let sdk = FakeCoverSDK { _, _ in
      #"{"ok":true,"result":"https://img.test/kw.jpg"}"#
    }
    let resolver = OnlineCoverResolver(sdk: sdk)
    let song = song(
      source: "kw",
      id: "kw-1",
      meta: ["songmid": .string("kw-1")]
    )

    let url = await resolver.url(for: song)

    XCTAssertEqual(url, "https://img.test/kw.jpg")
    XCTAssertEqual(sdk.calls.count, 1)
    XCTAssertEqual(sdk.calls[0].0, "kw")
    XCTAssertEqual(sdk.calls[0].1, "root")
    XCTAssertEqual(sdk.calls[0].2, "getPic")
    let payload = sdk.calls[0].3[0] as? [String: Any]
    XCTAssertEqual(payload?["songmid"] as? String, "kw-1")
  }

  func testKugouResolverAddsAudioIDFor32CharacterSongmid() async {
    let songmid = String(repeating: "a", count: 32)
    let sdk = FakeCoverSDK { _, _ in
      #"{"ok":true,"result":"https://img.test/kg.jpg"}"#
    }
    let resolver = OnlineCoverResolver(sdk: sdk)
    let song = song(
      source: "kg",
      id: songmid,
      meta: [
        "songmid": .string(songmid),
        "albumId": .string("album-1"),
        "hash": .string("hash-1"),
      ]
    )

    let url = await resolver.url(for: song)

    XCTAssertEqual(url, "https://img.test/kg.jpg")
    let payload = sdk.calls[0].3[0] as? [String: Any]
    XCTAssertEqual(payload?["audioId"] as? String, songmid)
    XCTAssertEqual(payload?["albumId"] as? String, "album-1")
    XCTAssertEqual(payload?["hash"] as? String, "hash-1")
  }

  func testResolverCachesFailureAndDoesNotRetry() async {
    var callCount = 0
    let sdk = FakeCoverSDK { _, _ in
      callCount += 1
      throw CoverTestError.failed
    }
    let resolver = OnlineCoverResolver(sdk: sdk)
    let song = song(
      source: "kw",
      id: "kw-2",
      meta: ["songmid": .string("kw-2")]
    )

    let first = await resolver.url(for: song)
    let second = await resolver.url(for: song)

    XCTAssertNil(first)
    XCTAssertNil(second)
    XCTAssertEqual(callCount, 1)
  }

  func testResolverSkipsUnsupportedSourceAndExistingCover() async {
    let sdk = FakeCoverSDK { _, _ in
      #"{"ok":true,"result":"https://img.test/unexpected.jpg"}"#
    }
    let resolver = OnlineCoverResolver(sdk: sdk)

    let existing = song(
      source: "kw",
      id: "kw-3",
      picUrl: "https://img.test/existing.jpg",
      meta: ["songmid": .string("kw-3")]
    )
    let existingURL = await resolver.url(for: existing)
    XCTAssertEqual(existingURL, "https://img.test/existing.jpg")

    let unsupported = song(
      source: "tx",
      id: "tx-1",
      meta: ["songmid": .string("tx-1")]
    )
    let unsupportedURL = await resolver.url(for: unsupported)
    XCTAssertNil(unsupportedURL)
    XCTAssertTrue(sdk.calls.isEmpty)
  }

  func testResolverReturnsNilWhenSDKEnvelopeFails() async {
    let sdk = FakeCoverSDK { _, _ in
      #"{"ok":false,"error":"temporary"}"#
    }
    let resolver = OnlineCoverResolver(sdk: sdk)
    let song = song(
      source: "kw",
      id: "kw-4",
      meta: ["songmid": .string("kw-4")]
    )

    let url = await resolver.url(for: song)

    XCTAssertNil(url)
  }

  func testFailureCacheDoesNotExtendTTLOnRepeatedAccess() async {
    var callCount = 0
    var clock = Date()
    let sdk = FakeCoverSDK { _, _ in
      callCount += 1
      if callCount == 1 {
        return #"{"ok":false,"error":"temporary"}"#
      }
      return #"{"ok":true,"result":"https://img.test/recovered.jpg"}"#
    }
    let resolver = OnlineCoverResolver(sdk: sdk, failureTTL: 10, now: { clock })
    let song = song(
      source: "kw",
      id: "kw-ttl",
      meta: ["songmid": .string("kw-ttl")]
    )

    let first = await resolver.url(for: song)
    clock = clock.addingTimeInterval(9)
    let second = await resolver.url(for: song)
    clock = clock.addingTimeInterval(2)
    let third = await resolver.url(for: song)

    XCTAssertNil(first)
    XCTAssertNil(second)
    XCTAssertEqual(third, "https://img.test/recovered.jpg")
    XCTAssertEqual(callCount, 2)
  }

  func testResolverRetriesFailureAfterTTL() async {
    var callCount = 0
    let sdk = FakeCoverSDK { _, _ in
      callCount += 1
      if callCount == 1 {
        return #"{"ok":false,"error":"temporary"}"#
      }
      return #"{"ok":true,"result":"https://img.test/recovered.jpg"}"#
    }
    let now = Date()
    let resolver = OnlineCoverResolver(sdk: sdk, failureTTL: 0, now: { now })
    let song = song(
      source: "kw",
      id: "kw-5",
      meta: ["songmid": .string("kw-5")]
    )

    let first = await resolver.url(for: song)
    let second = await resolver.url(for: song)

    XCTAssertNil(first)
    XCTAssertEqual(second, "https://img.test/recovered.jpg")
    XCTAssertEqual(callCount, 2)
  }

  func testResolverParsesEnvelopeFromRealMusicSDKRuntime() async throws {
    let script = """
    globalThis.__lx_msdk_call__ = function (callID, source, module, method, argsJSON) {
      const json = JSON.stringify({ ok: true, result: "https://img.test/runtime.jpg" })
      if (typeof globalThis.__lx_msdk_call_done__ === "function") {
        globalThis.__lx_msdk_call_done__(callID, json)
      }
      return json
    }
    """
    let runtime = try MusicSDKRuntime(script: script, timeout: 1)
    let resolver = OnlineCoverResolver(sdk: runtime)
    let song = song(
      source: "kw",
      id: "kw-runtime",
      meta: ["songmid": .string("kw-runtime")]
    )

    let url = await resolver.url(for: song)

    XCTAssertEqual(url, "https://img.test/runtime.jpg")
  }

  private func source(_ relative: String) -> String {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    return (try? String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)) ?? ""
  }

  func testCoverResolverIsInjectedIntoRootEnvironment() {
    let container = source("LxMusic/App/AppContainer.swift")
    let app = source("LxMusic/App/LxMusicApp.swift")

    XCTAssertTrue(container.contains("let coverResolver: OnlineCoverResolving"),
                  "AppContainer 应持有封面解析器")
    XCTAssertTrue(container.contains("let coverResolver = OnlineCoverResolver(sdk: runtime)"),
                  "AppContainer 应使用当前 runtime 创建封面解析器")
    XCTAssertTrue(app.contains(".environment(\\.onlineCoverResolver, container.coverResolver)"),
                  "根视图应注入封面解析器")
  }
}

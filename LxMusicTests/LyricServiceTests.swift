import XCTest
@testable import LxMusic

@MainActor
final class LyricServiceTests: XCTestCase {
  private final class StubProvider: RawLyricProviding {
    var result: Result<LyricPayload, Error>
    private(set) var callCount = 0

    init(_ result: Result<LyricPayload, Error>) {
      self.result = result
    }

    func rawLyric(for song: MusicInfo) async throws -> LyricPayload {
      callCount += 1
      return try result.get()
    }
  }

  private let song = MusicInfo(
    id: "kw_1",
    name: "song",
    singer: "artist",
    source: "kw",
    meta: ["songmid": .string("1")]
  )

  func testUsesFirstProvider() async {
    let first = StubProvider(.success(LyricPayload(lyric: "[00:01.00]first")))
    let second = StubProvider(.success(LyricPayload(lyric: "[00:01.00]second")))
    let service = LyricService(providers: [first, second])
    let lyric = await service.lyric(for: song)
    XCTAssertEqual(lyric?.lines.first?.text, "first")
    XCTAssertEqual(second.callCount, 0)
  }

  func testFallsBackOnFailure() async {
    let first = StubProvider(.failure(SourceRuntimeError.requestFailed("boom")))
    let second = StubProvider(.success(LyricPayload(lyric: "[00:01.00]fallback")))
    let service = LyricService(providers: [first, second])
    let lyric = await service.lyric(for: song)
    XCTAssertEqual(lyric?.lines.first?.text, "fallback")
  }

  func testFallsBackOnEmptyLyric() async {
    let first = StubProvider(.success(LyricPayload(lyric: "")))
    let second = StubProvider(.success(LyricPayload(lyric: "[00:01.00]second")))
    let service = LyricService(providers: [first, second])
    let lyric = await service.lyric(for: song)
    XCTAssertEqual(lyric?.lines.first?.text, "second")
  }

  func testReturnsNilWhenAllFail() async {
    let service = LyricService(providers: [
      StubProvider(.failure(SourceRuntimeError.requestFailed("a"))),
      StubProvider(.failure(SourceRuntimeError.requestFailed("b"))),
    ])
    let lyric = await service.lyric(for: song)
    XCTAssertNil(lyric)
  }

  func testParsesTranslation() async {
    let provider = StubProvider(.success(LyricPayload(
      lyric: "[00:01.00]hello",
      translation: "[00:01.00]你好"
    )))
    let service = LyricService(providers: [provider])
    let lyric = await service.lyric(for: song)
    XCTAssertEqual(lyric?.lines.first?.translation, "你好")
  }

  func testReturnsNilForUntimedLyric() async {
    let provider = StubProvider(.success(LyricPayload(lyric: "instrumental")))
    let service = LyricService(providers: [provider])
    let lyric = await service.lyric(for: song)
    XCTAssertEqual(lyric?.plainText, "instrumental")
  }
}

@MainActor
final class BuiltInLyricProviderTests: XCTestCase {
  private struct StubSDK: MusicSDKCalling {
    var response: String

    func call(source: String, module: String, method: String, arguments: [Any]) async throws -> String {
      XCTAssertEqual(source, "kw")
      XCTAssertEqual(module, "root")
      XCTAssertEqual(method, "getLyric")
      XCTAssertEqual(arguments.count, 2)
      return response
    }
  }

  private let song = MusicInfo(
    id: "kw_1",
    name: "song",
    singer: "artist",
    source: "kw",
    meta: ["songmid": .string("1")]
  )

  func testDecodesEnvelope() async throws {
    let json = """
    {"ok":true,"result":{"lyric":"[00:01.00]hello","tlyric":"[00:01.00]你好","rlyric":"","lxlyric":null}}
    """
    let provider = BuiltInLyricProvider(sdk: StubSDK(response: json))
    let payload = try await provider.rawLyric(for: song)
    XCTAssertEqual(payload.lyric, "[00:01.00]hello")
    XCTAssertEqual(payload.translation, "[00:01.00]你好")
  }

  func testThrowsOnEnvelopeError() async {
    let provider = BuiltInLyricProvider(sdk: StubSDK(response: #"{"ok":false,"error":"Get lyric failed"}"#))
    do {
      _ = try await provider.rawLyric(for: song)
      XCTFail("expected failure")
    } catch {
      XCTAssertEqual(error as? OnlineSourceError, .javascript("Get lyric failed"))
    }
  }

  func testThrowsOnEmptyResult() async {
    let provider = BuiltInLyricProvider(sdk: StubSDK(response: #"{"ok":true,"result":null}"#))
    do {
      _ = try await provider.rawLyric(for: song)
      XCTFail("expected failure")
    } catch {
      XCTAssertEqual(error as? OnlineSourceError, .invalidResponse)
    }
  }
}

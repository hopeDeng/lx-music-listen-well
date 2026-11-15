import Foundation

@MainActor
protocol RawLyricProviding {
  func rawLyric(for song: MusicInfo) async throws -> LyricPayload
}

@MainActor
final class LyricService {
  private let providers: [RawLyricProviding]

  init(providers: [RawLyricProviding]) {
    self.providers = providers
  }

  func lyric(for song: MusicInfo) async -> Lyric? {
    for provider in providers {
      guard let payload = try? await provider.rawLyric(for: song),
            !payload.lyric.isEmpty else {
        continue
      }
      let lyric = LyricParser.parse(
        lyric: payload.lyric,
        translation: payload.translation
      )
      if !lyric.isEmpty { return lyric }
    }
    return nil
  }
}

@MainActor
final class BuiltInLyricProvider: RawLyricProviding {
  private struct Envelope: Decodable {
    let ok: Bool
    let result: JSONValue?
    let error: String?
  }

  private let sdk: MusicSDKCalling

  init(sdk: MusicSDKCalling) {
    self.sdk = sdk
  }

  func rawLyric(for song: MusicInfo) async throws -> LyricPayload {
    let json = try await sdk.call(
      source: song.source,
      module: "root",
      method: "getLyric",
      arguments: [song.legacyObject, true]
    )
    let envelope = try JSONDecoder().decode(Envelope.self, from: Data(json.utf8))
    guard envelope.ok else {
      throw OnlineSourceError.javascript(envelope.error ?? "unknown")
    }
    guard let object = envelope.result?.objectValue,
          let lyric = object["lyric"]?.stringValue,
          !lyric.isEmpty else {
      throw OnlineSourceError.invalidResponse
    }
    let translation = object["tlyric"]?.stringValue
    return LyricPayload(
      lyric: lyric,
      translation: translation?.isEmpty == false ? translation : nil
    )
  }
}

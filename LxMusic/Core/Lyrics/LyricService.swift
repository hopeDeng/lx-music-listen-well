import Foundation

@MainActor
protocol RawLyricProviding {
  func rawLyric(for song: MusicInfo) async throws -> LyricPayload
  func rawLyric(for song: MusicInfo, sourceID: String?) async throws -> LyricPayload
}

extension RawLyricProviding {
  func rawLyric(for song: MusicInfo, sourceID: String?) async throws -> LyricPayload {
    try await rawLyric(for: song)
  }
}

@MainActor
final class LyricService {
  private let providers: [RawLyricProviding]

  init(providers: [RawLyricProviding]) {
    self.providers = providers
  }

  func lyric(for song: MusicInfo) async -> Lyric? {
    await lyric(for: song, sourceID: nil)
  }

  func lyric(for song: MusicInfo, sourceID: String?) async -> Lyric? {
    for provider in providers {
      guard let payload = try? await provider.rawLyric(for: song, sourceID: sourceID),
            !payload.lyric.isEmpty else {
        continue
      }
      let lyric = LyricParser.parse(
        lyric: payload.lyric,
        translation: payload.translation,
        roma: payload.roma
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
  private let fallbackSources: [String]

  init(sdk: MusicSDKCalling, fallbackSources: [String] = ["kg", "tx", "wy", "mg"]) {
    self.sdk = sdk
    self.fallbackSources = fallbackSources
  }

  func rawLyric(for song: MusicInfo) async throws -> LyricPayload {
    do {
      return try await payload(source: song.source, song: song)
    } catch {
      let primaryError = error
      for source in fallbackSources where source != song.source {
        guard let candidate = try? await searchSong(source: source, for: song),
              let fallback = try? await payload(source: source, song: candidate) else {
          continue
        }
        return fallback
      }
      throw primaryError
    }
  }

  private func payload(source: String, song: MusicInfo) async throws -> LyricPayload {
    let json = try await sdk.call(
      source: source,
      module: "root",
      method: "getLyric",
      arguments: [song.legacyObject, true]
    )
    let envelope = try decode(json)
    guard envelope.ok else {
      throw OnlineSourceError.javascript(envelope.error ?? "unknown")
    }
    guard let object = envelope.result?.objectValue,
          let lyric = object["lyric"]?.stringValue,
          !lyric.isEmpty else {
      throw OnlineSourceError.invalidResponse
    }
    let translation = object["tlyric"]?.stringValue
    let roma = object["rlyric"]?.stringValue ?? object["romalrc"]?.stringValue
    return LyricPayload(
      lyric: lyric,
      translation: translation?.isEmpty == false ? translation : nil,
      roma: roma?.isEmpty == false ? roma : nil
    )
  }

  private func searchSong(source: String, for song: MusicInfo) async throws -> MusicInfo? {
    let keyword = [song.name, song.singer]
      .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
      .joined(separator: " ")
    guard !keyword.isEmpty else { return nil }

    let json = try await sdk.call(
      source: source,
      module: "musicSearch",
      method: "search",
      arguments: [keyword, 1, 10]
    )
    let envelope = try decode(json)
    guard envelope.ok,
          let list = envelope.result?.objectValue?["list"]?.arrayValue else {
      return nil
    }

    let candidates = list
      .compactMap(\.objectValue)
      .map { OnlineSong(raw: $0, fallbackSource: source) }
    let targetName = Self.normalized(song.name)
    let targetSinger = Self.normalized(song.singer)
    let matched = candidates.first { candidate in
      guard Self.normalized(candidate.name) == targetName else { return false }
      let singer = Self.normalized(candidate.singer)
      return targetSinger.isEmpty
        || singer.contains(targetSinger)
        || targetSinger.contains(singer)
    } ?? candidates.first { Self.normalized($0.name) == targetName }

    return matched.map(MusicInfo.init(onlineSong:))
  }

  private func decode(_ json: String) throws -> Envelope {
    try JSONDecoder().decode(Envelope.self, from: Data(json.utf8))
  }

  private static func normalized(_ value: String) -> String {
    value
      .lowercased()
      .replacingOccurrences(of: " ", with: "")
      .replacingOccurrences(of: "　", with: "")
  }
}

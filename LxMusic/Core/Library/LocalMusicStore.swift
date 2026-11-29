import Foundation

@MainActor
final class LocalMusicStore: ObservableObject {
  static let source = "local"
  static let audioExtensions: Set<String> = [
    "mp3", "m4a", "aac", "wav", "flac", "ogg", "opus", "aiff", "aif", "ape",
  ]

  @Published private(set) var songs: [MusicInfo] = []

  private let fileManager = FileManager.default
  let directory: URL

  init(directory: URL? = nil) {
    let base = directory ?? fileManager
      .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("LxMusic/LocalMusic", isDirectory: true)
    self.directory = base
    try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
    reload()
  }

  func reload() {
    let urls = (try? fileManager.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: [.contentModificationDateKey],
      options: [.skipsHiddenFiles]
    )) ?? []

    songs = urls
      .filter { Self.audioExtensions.contains($0.pathExtension.lowercased()) }
      .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
      .map(song(for:))
  }

  func url(for song: MusicInfo) -> URL? {
    guard song.source == Self.source else { return nil }
    let fileName = song.meta["fileName"]?.stringValue ?? song.id
    let url = directory.appendingPathComponent(fileName)
    return fileManager.fileExists(atPath: url.path) ? url : nil
  }

  @discardableResult
  func importFiles(_ urls: [URL]) -> Int {
    var imported = 0
    for url in urls {
      guard Self.audioExtensions.contains(url.pathExtension.lowercased()) else { continue }
      let accessing = url.startAccessingSecurityScopedResource()
      defer {
        if accessing { url.stopAccessingSecurityScopedResource() }
      }
      let target = directory.appendingPathComponent(url.lastPathComponent)
      do {
        if fileManager.fileExists(atPath: target.path) {
          try fileManager.removeItem(at: target)
        }
        try fileManager.copyItem(at: url, to: target)
        imported += 1
      } catch {
        continue
      }
    }
    if imported > 0 { reload() }
    return imported
  }

  func delete(_ song: MusicInfo) {
    guard let url = url(for: song) else { return }
    try? fileManager.removeItem(at: url)
    reload()
  }

  func saveDownloadedFile(at tempURL: URL, fileName: String) throws {
    let target = directory.appendingPathComponent(fileName)
    if fileManager.fileExists(atPath: target.path) {
      try fileManager.removeItem(at: target)
    }
    try fileManager.copyItem(at: tempURL, to: target)
    reload()
  }

  private func song(for url: URL) -> MusicInfo {
    let fileName = url.lastPathComponent
    let base = url.deletingPathExtension().lastPathComponent
    let parts = base.components(separatedBy: " - ")
    let singer: String
    let name: String
    if parts.count > 1 {
      singer = parts[0].trimmingCharacters(in: .whitespaces)
      name = parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces)
    } else {
      singer = "本地音乐"
      name = base
    }
    return MusicInfo(
      id: fileName,
      name: name.isEmpty ? base : name,
      singer: singer.isEmpty ? "本地音乐" : singer,
      source: Self.source,
      meta: ["fileName": .string(fileName)]
    )
  }
}

@MainActor
final class LocalAwareSourceProvider: SourceURLProviding {
  private let remote: ScriptSourceManager
  private let local: LocalMusicStore

  init(remote: ScriptSourceManager, local: LocalMusicStore) {
    self.remote = remote
    self.local = local
  }

  var isLoaded: Bool { remote.isLoaded }

  var sourceCandidates: [ScriptSourceCandidate] { remote.sourceCandidates }

  func sourceCandidates(for song: MusicInfo) -> [ScriptSourceCandidate] {
    if local.url(for: song) != nil {
      return [ScriptSourceCandidate(id: "local", name: "")]
    }
    return remote.sourceCandidates
  }

  func musicURL(for song: MusicInfo) async throws -> URL {
    if let url = local.url(for: song) {
      return url
    }
    return try await remote.musicURL(for: song)
  }

  func musicURL(for song: MusicInfo, sourceID: String) async throws -> URL {
    if let url = local.url(for: song) {
      return url
    }
    return try await remote.musicURL(for: song, sourceID: sourceID)
  }

  func picURL(for song: MusicInfo, sourceID: String) async -> URL? {
    if local.url(for: song) != nil { return nil }
    return await remote.picURL(for: song, sourceID: sourceID)
  }
}

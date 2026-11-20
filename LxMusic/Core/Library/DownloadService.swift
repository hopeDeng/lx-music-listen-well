import Foundation

protocol FileDownloading {
  func download(from url: URL) async throws -> (file: URL, mimeType: String?)
}

final class URLSessionFileDownloader: FileDownloading {
  private let session: URLSession

  init(session: URLSession = .shared) {
    self.session = session
  }

  func download(from url: URL) async throws -> (file: URL, mimeType: String?) {
    let (temp, response) = try await session.download(from: url)
    return (temp, (response as? HTTPURLResponse)?.mimeType)
  }
}

@MainActor
final class DownloadService: ObservableObject {
  @Published private(set) var downloadingIDs: Set<String> = []
  @Published private(set) var toast: String?

  private let sources: SourceURLProviding
  private let local: LocalMusicStore
  private let downloader: FileDownloading
  private var toastTask: Task<Void, Never>?

  init(sources: SourceURLProviding, local: LocalMusicStore, downloader: FileDownloading) {
    self.sources = sources
    self.local = local
    self.downloader = downloader
  }

  func isDownloaded(_ song: MusicInfo) -> Bool {
    guard song.source != LocalMusicStore.source else { return true }
    return local.songs.contains {
      $0.name == song.name && $0.singer == song.singer
    }
  }

  func download(_ song: MusicInfo) {
    guard song.source != LocalMusicStore.source else {
      showToast("本地歌曲无需下载")
      return
    }
    guard !downloadingIDs.contains(song.id) else { return }
    downloadingIDs.insert(song.id)

    Task {
      defer { downloadingIDs.remove(song.id) }
      do {
        let remote = try await sources.musicURL(for: song)
        let result = try await downloader.download(from: remote)
        let ext = Self.inferExtension(mimeType: result.mimeType, url: remote)
        let fileName = Self.fileName(for: song, ext: ext)
        try local.saveDownloadedFile(at: result.file, fileName: fileName)
        showToast("已保存到本地音乐")
      } catch {
        showToast("下载失败：\(error.localizedDescription)")
      }
    }
  }

  func showToast(_ text: String) {
    toast = text
    toastTask?.cancel()
    toastTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 2_200_000_000)
      guard !Task.isCancelled else { return }
      self?.toast = nil
    }
  }

  nonisolated static func inferExtension(mimeType: String?, url: URL) -> String {
    let pathExt = url.pathExtension.lowercased()
    if LocalMusicStore.audioExtensions.contains(pathExt) {
      return pathExt
    }
    switch mimeType?.lowercased() {
    case "audio/mpeg", "audio/mp3": return "mp3"
    case "audio/flac", "audio/x-flac": return "flac"
    case "audio/mp4", "audio/x-m4a", "audio/m4a": return "m4a"
    case "audio/aac": return "aac"
    case "audio/ogg": return "ogg"
    case "audio/opus": return "opus"
    case "audio/wav", "audio/x-wav", "audio/wave": return "wav"
    case "audio/aiff", "audio/x-aiff": return "aiff"
    default: return "mp3"
    }
  }

  nonisolated static func fileName(for song: MusicInfo, ext: String) -> String {
    let raw = "\(song.singer) - \(song.name)"
    let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>\n\r\t")
    let cleaned = raw
      .components(separatedBy: invalid)
      .joined(separator: "_")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let base = String(cleaned.prefix(80))
    return "\(base.isEmpty ? "download" : base).\(ext)"
  }
}

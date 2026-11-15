import Foundation

@MainActor
protocol AudioPlaying: AnyObject {
  var current: MusicInfo? { get }
  var state: PlaybackState { get }
  var errorMessage: String? { get }
  var onNext: (() -> Void)? { get set }
  var onPrevious: (() -> Void)? { get set }

  func play(_ music: MusicInfo, url: URL)
  func play()
  func pause()
  func toggle()
  func seek(to time: Double)
}

extension PlayerEngine: AudioPlaying {}

@MainActor
protocol SourceURLProviding: AnyObject {
  var isLoaded: Bool { get }
  func musicURL(for song: MusicInfo) async throws -> URL
}

extension ScriptSourceManager: SourceURLProviding, RawLyricProviding {}

@MainActor
protocol LyricLoading {
  func lyric(for song: MusicInfo) async -> Lyric?
}

extension LyricService: LyricLoading {}

enum PlayMode: String, CaseIterable {
  case sequence
  case single
  case shuffle

  var symbol: String {
    switch self {
    case .sequence: return "repeat"
    case .single: return "repeat.1"
    case .shuffle: return "shuffle"
    }
  }

  var next: PlayMode {
    switch self {
    case .sequence: return .single
    case .single: return .shuffle
    case .shuffle: return .sequence
    }
  }
}

@MainActor
final class PlaybackController: ObservableObject {
  @Published private(set) var queue: [MusicInfo] = []
  @Published var playMode: PlayMode = .sequence
  @Published private(set) var currentIndex: Int?
  @Published private(set) var loadingSongID: String?
  @Published private(set) var lyric: Lyric?
  @Published var errorMessage: String?

  private let player: AudioPlaying
  private let sources: SourceURLProviding
  private let lyrics: LyricLoading?
  private var loadTask: Task<Void, Never>?
  private var lyricTask: Task<Void, Never>?

  init(player: AudioPlaying, sources: SourceURLProviding, lyrics: LyricLoading? = nil) {
    self.player = player
    self.sources = sources
    self.lyrics = lyrics
    player.onNext = { [weak self] in self?.playNext() }
    player.onPrevious = { [weak self] in self?.playPrevious() }
  }

  var current: MusicInfo? {
    guard let currentIndex, queue.indices.contains(currentIndex) else { return nil }
    return queue[currentIndex]
  }

  func play(queue: [MusicInfo], startingAt index: Int) {
    guard !queue.isEmpty else { return }
    self.queue = queue
    currentIndex = min(max(index, 0), queue.count - 1)
    loadAndPlayCurrent()
  }

  func play(_ song: MusicInfo) {
    play(queue: [song], startingAt: 0)
  }

  func playNext() {
    guard !queue.isEmpty else { return }
    switch playMode {
    case .single:
      break
    case .shuffle:
      guard queue.count > 1 else { break }
      let current = currentIndex ?? 0
      var next = current
      while next == current {
        next = Int.random(in: 0..<queue.count)
      }
      currentIndex = next
    case .sequence:
      currentIndex = ((currentIndex ?? -1) + 1) % queue.count
    }
    loadAndPlayCurrent()
  }

  func playPrevious() {
    guard !queue.isEmpty else { return }
    currentIndex = ((currentIndex ?? 0) - 1 + queue.count) % queue.count
    loadAndPlayCurrent()
  }

  private func loadAndPlayCurrent() {
    guard let currentIndex, queue.indices.contains(currentIndex) else { return }
    let song = queue[currentIndex]
    loadTask?.cancel()
    lyricTask?.cancel()
    lyric = nil
    loadingSongID = song.id
    errorMessage = nil

    loadTask = Task { [weak self] in
      guard let self else { return }
      do {
        let url = try await sources.musicURL(for: song)
        guard !Task.isCancelled else { return }
        player.play(song, url: url)
        loadLyric(for: song)
      } catch {
        guard !Task.isCancelled else { return }
        errorMessage = error.localizedDescription
      }
      if !Task.isCancelled {
        loadingSongID = nil
      }
    }
  }

  private func loadLyric(for song: MusicInfo) {
    guard let lyrics else { return }
    lyricTask?.cancel()
    lyricTask = Task { [weak self] in
      let lyric = await lyrics.lyric(for: song)
      guard !Task.isCancelled, let self, self.current?.id == song.id else { return }
      self.lyric = lyric
    }
  }
}

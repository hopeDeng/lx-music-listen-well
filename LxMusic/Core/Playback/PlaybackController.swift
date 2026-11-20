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
  @Published var lyricOffset: TimeInterval {
    didSet {
      let clamped = min(max(lyricOffset, Self.lyricOffsetRange.lowerBound), Self.lyricOffsetRange.upperBound)
      if clamped != lyricOffset {
        lyricOffset = clamped
        return
      }
      defaults.set(lyricOffset, forKey: Self.lyricOffsetKey)
    }
  }

  static let lyricOffsetKey = "playback.lyricOffset"
  static let lyricOffsetRange: ClosedRange<TimeInterval> = -5...5

  var onSongPlayed: ((MusicInfo) -> Void)?

  private let player: AudioPlaying
  private let sources: SourceURLProviding
  private let lyrics: LyricLoading?
  private let defaults: UserDefaults
  private var loadTask: Task<Void, Never>?
  private var lyricTask: Task<Void, Never>?

  init(
    player: AudioPlaying,
    sources: SourceURLProviding,
    lyrics: LyricLoading? = nil,
    defaults: UserDefaults = .standard
  ) {
    self.player = player
    self.sources = sources
    self.lyrics = lyrics
    self.defaults = defaults
    let stored = defaults.double(forKey: Self.lyricOffsetKey)
    lyricOffset = min(max(stored, Self.lyricOffsetRange.lowerBound), Self.lyricOffsetRange.upperBound)
    player.onNext = { [weak self] in self?.playNext() }
    player.onPrevious = { [weak self] in self?.playPrevious() }
  }

  func adjustLyricOffset(by delta: TimeInterval) {
    lyricOffset = lyricOffset + delta
  }

  func resetLyricOffset() {
    lyricOffset = 0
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

  func playSingle(_ song: MusicInfo) {
    if let index = queue.firstIndex(where: {
      $0.id == song.id && $0.source == song.source
    }) {
      currentIndex = index
      loadAndPlayCurrent()
      return
    }

    guard let currentIndex, queue.indices.contains(currentIndex) else {
      play(queue: [song], startingAt: 0)
      return
    }

    queue.insert(song, at: currentIndex + 1)
    self.currentIndex = currentIndex + 1
    loadAndPlayCurrent()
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

  func playNext(_ song: MusicInfo) {
    guard let currentIndex, queue.indices.contains(currentIndex) else {
      play(song)
      return
    }
    guard !(queue[currentIndex].id == song.id && queue[currentIndex].source == song.source) else {
      return
    }
    var index = currentIndex
    if let existing = queue.firstIndex(where: { $0.id == song.id && $0.source == song.source }) {
      queue.remove(at: existing)
      if existing < index { index -= 1 }
    }
    queue.insert(song, at: min(index + 1, queue.count))
    self.currentIndex = index
  }

  /// 换源：队列内原位替换同 id+source 的歌曲（对照 Android handleToggleSource 的队列同步）。
  /// 非当前曲仅替换不重载；正在播放该曲时替换后重新加载播放。
  func replaceSong(_ old: MusicInfo, with new: MusicInfo) {
    guard let index = queue.firstIndex(where: {
      $0.id == old.id && $0.source == old.source
    }) else { return }
    let wasCurrent = currentIndex == index
    queue[index] = new
    if wasCurrent {
      loadAndPlayCurrent()
    }
  }

  func removeFromQueue(at index: Int) {
    guard queue.indices.contains(index) else { return }
    let wasCurrent = currentIndex == index
    queue.remove(at: index)

    guard let current = currentIndex else { return }
    if queue.isEmpty {
      currentIndex = nil
      player.pause()
      return
    }
    if index < current {
      currentIndex = current - 1
    } else if wasCurrent {
      currentIndex = min(index, queue.count - 1)
      loadAndPlayCurrent()
    }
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
    onSongPlayed?(song)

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

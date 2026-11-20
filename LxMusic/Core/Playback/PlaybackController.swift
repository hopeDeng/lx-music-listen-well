import Foundation

@MainActor
protocol AudioPlaying: AnyObject {
  var current: MusicInfo? { get }
  var state: PlaybackState { get }
  var errorMessage: String? { get }
  var onNext: (() -> Void)? { get set }
  var onPrevious: (() -> Void)? { get set }
  var rate: Float { get set }
  var volume: Float { get set }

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

@MainActor
final class PlaybackController: ObservableObject {
  @Published private(set) var queue: [MusicInfo] = []
  @Published var playMode: PlayMode {
    didSet { defaults.set(playMode.rawValue, forKey: Self.playModeKey) }
  }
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
  /// 倍速 0.6...2.0（对照 Android SettingPlaybackRate 60-200），写设置并同步引擎。
  @Published var playbackRate: Double {
    didSet {
      let clamped = min(max(playbackRate, Self.playbackRateRange.lowerBound), Self.playbackRateRange.upperBound)
      if clamped != playbackRate {
        playbackRate = clamped
        return
      }
      defaults.set(playbackRate, forKey: Self.playbackRateKey)
      player.rate = Float(playbackRate)
    }
  }
  /// 音量 0...1（对照 Android SettingPopup Volume 0-100），写设置并同步引擎。
  @Published var volume: Double {
    didSet {
      let clamped = min(max(volume, Self.volumeRange.lowerBound), Self.volumeRange.upperBound)
      if clamped != volume {
        volume = clamped
        return
      }
      defaults.set(volume, forKey: Self.volumeKey)
      player.volume = Float(volume)
    }
  }

  static let lyricOffsetKey = "playback.lyricOffset"
  static let lyricOffsetRange: ClosedRange<TimeInterval> = -5...5
  static let playModeKey = "player.togglePlayMethod"
  static let playbackRateKey = "player.playbackRate"
  static let playbackRateRange: ClosedRange<Double> = 0.6...2.0
  static let volumeKey = "player.volume"
  static let volumeRange: ClosedRange<Double> = 0...1

  /// 随机模式已播历史（去重 append，不持久化；对照 Android store/player playedList）。
  private(set) var playedList: [Int] = []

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
    let storedMode = defaults.string(forKey: Self.playModeKey) ?? PlayMode.listLoop.rawValue
    playMode = PlayMode(rawValue: storedMode) ?? .listLoop
    let storedRate = defaults.object(forKey: Self.playbackRateKey) == nil ? 1 : defaults.double(forKey: Self.playbackRateKey)
    playbackRate = min(max(storedRate, Self.playbackRateRange.lowerBound), Self.playbackRateRange.upperBound)
    let storedVolume = defaults.object(forKey: Self.volumeKey) == nil ? 1 : defaults.double(forKey: Self.volumeKey)
    volume = min(max(storedVolume, Self.volumeRange.lowerBound), Self.volumeRange.upperBound)
    player.rate = Float(playbackRate)
    player.volume = Float(volume)
    player.onNext = { [weak self] in self?.playNext(manual: false) }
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
    playedList = []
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
    playNext(manual: true)
  }

  /// manual=true 为用户点击下一曲；false 为播放结束自动切歌（语义见 PlayNextPolicy）。
  /// 策略返回 nil（list 末尾 / none 自动停）→ 暂停不切歌。
  func playNext(manual: Bool) {
    guard !queue.isEmpty else { return }
    guard let next = PlayNextPolicy.nextIndex(
      mode: playMode,
      count: queue.count,
      current: currentIndex,
      played: playedList,
      manual: manual,
      randomPick: { Int.random(in: $0) }
    ) else {
      player.pause()
      return
    }
    currentIndex = next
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
    guard let prev = PlayNextPolicy.prevIndex(
      mode: playMode,
      count: queue.count,
      current: currentIndex,
      played: playedList,
      randomPick: { Int.random(in: $0) }
    ) else { return }
    currentIndex = prev
    loadAndPlayCurrent()
  }

  private func loadAndPlayCurrent() {
    guard let currentIndex, queue.indices.contains(currentIndex) else { return }
    if !playedList.contains(currentIndex) {
      playedList.append(currentIndex)
    }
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

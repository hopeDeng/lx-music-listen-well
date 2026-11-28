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
  func restoreCurrent(_ music: MusicInfo)
  func refreshNowPlayingArtwork(_ music: MusicInfo)
  func clearCurrent()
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
  /// 当前播放来源列表 id（对齐 Android playMusicInfo.listId；nil=临时/未知来源）。
  @Published private(set) var currentListID: String?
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
  static let timeoutExitPlayedKey = "player.timeoutExitPlayed"
  static let isSavePlayTimeKey = "player.isSavePlayTime"
  static let isAutoCleanPlayedListKey = "player.isAutoCleanPlayedList"
  static let savedPlayInfoKey = "playback.savedPlayInfo"

  /// 进度存档（对照 Android savePlayInfo；songs 全量以便跨启动恢复队列）。
  struct SavedPlayInfo: Codable, Equatable {
    let songs: [MusicInfo]
    let index: Int
    let time: Double
  }

  /// 随机模式已播历史（去重 append，不持久化；对照 Android store/player playedList）。
  private(set) var playedList: [Int] = []

  var onSongPlayed: ((MusicInfo) -> Void)?

  private let player: AudioPlaying
  private let sources: SourceURLProviding
  private let lyrics: LyricLoading?
  private let coverResolver: OnlineCoverResolving
  private let defaults: UserDefaults
  private let autoNextDelay: TimeInterval
  private let saveInterval: TimeInterval
  /// 不喜欢判定（DislikeStore.hasDislike），nil 时不跳过（对照 Android dislike 切歌）。
  private let dislike: ((MusicInfo) -> Bool)?
  private var loadTask: Task<Void, Never>?
  private var lyricTask: Task<Void, Never>?
  private var saveTimer: Timer?
  private var sleepTimer: SleepTimer?
  /// 定时退出「播完当前曲再退出」标志（对照 Android timeoutExit.ts）。
  private var stopAfterCurrent = false
  /// 恢复存档后待引擎就绪应用的进度。
  private var pendingRestoreTime: Double?

  init(
    player: AudioPlaying,
    sources: SourceURLProviding,
    lyrics: LyricLoading? = nil,
    defaults: UserDefaults = .standard,
    autoNextDelay: TimeInterval = 5,
    saveInterval: TimeInterval = 2,
    dislike: ((MusicInfo) -> Bool)? = nil,
    coverResolver: OnlineCoverResolving = NoopOnlineCoverResolver()
  ) {
    self.player = player
    self.sources = sources
    self.lyrics = lyrics
    self.coverResolver = coverResolver
    self.defaults = defaults
    self.autoNextDelay = autoNextDelay
    self.saveInterval = saveInterval
    self.dislike = dislike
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
    restorePlayInfoIfEnabled()
    startSaveTimer()
  }

  deinit {
    saveTimer?.invalidate()
  }

  /// 装配定时退出（壳持有 SleepTimer，控制器裁定 onFire 语义）。
  func configureSleepTimer(_ timer: SleepTimer) {
    sleepTimer = timer
    timer.onFire = { [weak self] in self?.handleTimeoutExit() }
  }

  /// 对照 Android timeoutExit.ts：到时若 timeoutExitPlayed && 正在播 → 播完当前曲退出，否则直接暂停。
  private func handleTimeoutExit() {
    if settingBool(Self.timeoutExitPlayedKey, default: true) && player.state.isPlaying {
      stopAfterCurrent = true
    } else {
      player.pause()
    }
  }

  /// 启动自动播放：存档队列恢复后重新走 URL 解析并播放。
  func startupAutoPlayIfNeeded() {
    guard current != nil, loadingSongID == nil, !player.state.isPlaying else { return }
    loadAndPlayCurrent()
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

  func play(queue: [MusicInfo], startingAt index: Int, listID: String? = nil) {
    guard !queue.isEmpty else { return }
    let shouldClearPlayedList = settingBool(Self.isAutoCleanPlayedListKey, default: false)
      || currentListID != listID
    self.queue = queue
    self.currentListID = listID
    if shouldClearPlayedList { playedList = [] }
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
    if !manual && stopAfterCurrent {
      // 定时退出 played 模式：播完当前曲即退出，不切歌。
      stopAfterCurrent = false
      sleepTimer?.cancel()
      player.pause()
      return
    }
    guard let next = DislikeSkip.nextIndex(
      mode: playMode,
      count: queue.count,
      current: currentIndex,
      played: playedList,
      manual: manual,
      randomPick: { Int.random(in: $0) },
      isDisliked: { [queue, dislike] idx in dislike?(queue[idx]) ?? false }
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
      player.clearCurrent()
      clearSavedPlayInfo()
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

  private func hydratedCover(for song: MusicInfo) async -> MusicInfo {
    if let picUrl = song.picUrl, !picUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return song }
    guard let resolved = await coverResolver.url(for: song) else { return song }
    let picUrl = resolved.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !picUrl.isEmpty else { return song }
    return MusicInfo(
      id: song.id,
      name: song.name,
      singer: song.singer,
      source: song.source,
      interval: song.interval,
      albumName: song.albumName,
      picUrl: picUrl,
      meta: song.meta
    )
  }

  private func hydrateCurrentCover(for song: MusicInfo, at index: Int) async {
    let hydrated = await hydratedCover(for: song)
    guard !Task.isCancelled else { return }
    guard currentIndex == index, queue.indices.contains(index), queue[index] == song else { return }
    guard player.current?.id == song.id, player.current?.source == song.source else { return }
    queue[index] = hydrated
    player.restoreCurrent(hydrated)
    if hydrated.picUrl != song.picUrl {
      player.refreshNowPlayingArtwork(hydrated)
    }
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
      let index = currentIndex
      // 对照 Android playerEvent.ts:89-114 前台语义：失败同曲重试一次，仍败延迟后自动 next。
      // Backlog：后台直接 next、URL 刷新 2 次完整重试、25s 加载超时兜底。
      var lastError: Error?
      for _ in 0..<2 {
        do {
          let url = try await sources.musicURL(for: song)
          guard !Task.isCancelled else { return }
          player.play(song, url: url)
          if let time = pendingRestoreTime {
            player.seek(to: time)
            pendingRestoreTime = nil
          }
          loadLyric(for: song)
          loadingSongID = nil
          await hydrateCurrentCover(for: song, at: index)
          lastError = nil
          break
        } catch {
          guard !Task.isCancelled else { return }
          lastError = error
        }
      }
      if let lastError {
        errorMessage = lastError.localizedDescription
        loadingSongID = nil
        if autoNextDelay > 0 {
          try? await Task.sleep(nanoseconds: UInt64(autoNextDelay * 1_000_000_000))
        }
        guard !Task.isCancelled,
              current?.id == song.id, current?.source == song.source else { return }
        playNext(manual: false)
        return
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

  // MARK: - 进度保存/恢复（播放列表始终持久化，启动时自动恢复）

  private func settingBool(_ key: String, default fallback: Bool) -> Bool {
    defaults.object(forKey: key) as? Bool ?? fallback
  }

  /// init 恢复：存档有效 → 恢复 queue/index（paused），seek 存档进度；
  /// 引擎就绪加载后再应用一次（pendingRestoreTime）。
  private func restorePlayInfoIfEnabled() {
    guard let data = defaults.data(forKey: Self.savedPlayInfoKey),
          let info = try? JSONDecoder().decode(SavedPlayInfo.self, from: data),
          !info.songs.isEmpty,
          info.songs.indices.contains(info.index) else { return }
    queue = info.songs
    currentIndex = info.index
    player.restoreCurrent(info.songs[info.index])
    let time = settingBool(Self.isSavePlayTimeKey, default: false) ? info.time : 0
    pendingRestoreTime = time
    player.seek(to: time)
  }

  /// 节流保存（saveInterval 默认 2s；注入 0 时用 0.05s 快拍供测试）。
  private func startSaveTimer() {
    saveTimer?.invalidate()
    let interval = saveInterval > 0 ? saveInterval : 0.05
    let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.savePlayInfoIfEnabled() }
    }
    RunLoop.main.add(timer, forMode: .common)
    saveTimer = timer
  }

  private func savePlayInfoIfEnabled() {
    guard let currentIndex, queue.indices.contains(currentIndex) else { return }
    let time = settingBool(Self.isSavePlayTimeKey, default: false) ? player.state.currentTime : 0
    let info = SavedPlayInfo(songs: queue, index: currentIndex, time: time)
    if let data = try? JSONEncoder().encode(info) {
      defaults.set(data, forKey: Self.savedPlayInfoKey)
    }
  }

  /// 队列清空时清存档。
  private func clearSavedPlayInfo() {
    defaults.removeObject(forKey: Self.savedPlayInfoKey)
  }
}

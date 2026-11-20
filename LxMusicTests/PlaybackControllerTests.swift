import XCTest
@testable import LxMusic

@MainActor
private final class FakePlayer: AudioPlaying {
  var current: MusicInfo?
  var state = PlaybackState()
  var errorMessage: String?
  var onNext: (() -> Void)?
  var onPrevious: (() -> Void)?
  var played: [(MusicInfo, URL)] = []
  var pauseCount = 0
  var rate: Float = 1
  var volume: Float = 1

  func play(_ music: MusicInfo, url: URL) {
    current = music
    played.append((music, url))
  }
  func play() { state.isPlaying = true }
  func pause() {
    state.isPlaying = false
    pauseCount += 1
  }
  func toggle() { state.isPlaying.toggle() }
  func seek(to time: Double) { state.currentTime = time }
}

@MainActor
private final class FakeSource: SourceURLProviding {
  var isLoaded = true
  var error: Error?
  var requested: [MusicInfo] = []

  func musicURL(for song: MusicInfo) async throws -> URL {
    requested.append(song)
    if let error { throw error }
    return URL(string: "https://cdn.test/\(song.id).mp3")!
  }
}

@MainActor
private final class FakeLyrics: LyricLoading {
  var lyrics: [String: Lyric] = [:]
  private(set) var requested: [MusicInfo] = []

  func lyric(for song: MusicInfo) async -> Lyric? {
    requested.append(song)
    return lyrics[song.id]
  }
}

@MainActor
final class PlaybackControllerTests: XCTestCase {
  private func song(_ id: String) -> MusicInfo {
    MusicInfo(id: id, name: "song-\(id)", singer: "artist", source: "kw")
  }

  private func waitUntil(
    timeout: TimeInterval = 1,
    _ condition: @escaping () -> Bool
  ) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
      try? await Task.sleep(nanoseconds: 10_000_000)
    }
  }

  private func freshDefaults() -> UserDefaults {
    UserDefaults(suiteName: "PlaybackControllerTests.\(UUID().uuidString)")!
  }

  func testPlayQueueLoadsStartingSong() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    let queue = [song("a"), song("b"), song("c")]

    controller.play(queue: queue, startingAt: 1)
    await waitUntil { player.played.count == 1 }

    XCTAssertEqual(controller.queue.map(\.id), ["a", "b", "c"])
    XCTAssertEqual(controller.currentIndex, 1)
    XCTAssertEqual(player.played.first?.0.id, "b")
    XCTAssertEqual(player.played.first?.1.absoluteString, "https://cdn.test/b.mp3")
    XCTAssertNil(controller.errorMessage)
  }

  func testNextWrapsAround() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b")], startingAt: 1)
    await waitUntil { player.played.count == 1 }

    controller.playNext()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.currentIndex, 0)
    XCTAssertEqual(player.played.last?.0.id, "a")
  }

  func testPreviousWrapsAround() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.playPrevious()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.currentIndex, 1)
    XCTAssertEqual(player.played.last?.0.id, "b")
  }

  func testPlayerCallbackAdvancesQueue() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    player.onNext?()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.currentIndex, 1)
  }

  func testLoadFailureSetsError() async {
    let player = FakePlayer()
    let source = FakeSource()
    source.error = SourceRuntimeError.initFailed("boom")
    let controller = PlaybackController(player: player, sources: source)

    controller.play(queue: [song("a")], startingAt: 0)
    await waitUntil { controller.errorMessage != nil }

    XCTAssertEqual(controller.errorMessage, "音源脚本初始化失败：boom")
    XCTAssertTrue(player.played.isEmpty)
    XCTAssertEqual(controller.currentIndex, 0)
  }

  func testLoadsLyricAfterPlaybackStarts() async {
    let player = FakePlayer()
    let source = FakeSource()
    let lyrics = FakeLyrics()
    lyrics.lyrics["a"] = Lyric(lines: [LyricLine(time: 1, text: "hello")])
    let controller = PlaybackController(player: player, sources: source, lyrics: lyrics)

    controller.play(queue: [song("a")], startingAt: 0)
    await waitUntil { controller.lyric != nil }

    XCTAssertEqual(controller.lyric?.lines.first?.text, "hello")
    XCTAssertEqual(lyrics.requested.map(\.id), ["a"])
  }

  func testLyricUpdatesWhenSongChanges() async {
    let player = FakePlayer()
    let source = FakeSource()
    let lyrics = FakeLyrics()
    lyrics.lyrics["a"] = Lyric(lines: [LyricLine(time: 1, text: "first")])
    lyrics.lyrics["b"] = Lyric(lines: [LyricLine(time: 1, text: "second")])
    let controller = PlaybackController(player: player, sources: source, lyrics: lyrics)

    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { controller.lyric?.lines.first?.text == "first" }

    controller.playNext()
    await waitUntil { player.played.count == 2 && controller.lyric?.lines.first?.text == "second" }

    XCTAssertEqual(controller.lyric?.lines.first?.text, "second")
  }

  func testMissingLyricDoesNotBreakPlayback() async {
    let player = FakePlayer()
    let source = FakeSource()
    let lyrics = FakeLyrics()
    let controller = PlaybackController(player: player, sources: source, lyrics: lyrics)

    controller.play(queue: [song("a")], startingAt: 0)
    await waitUntil { lyrics.requested.count == 1 && !player.played.isEmpty }

    XCTAssertNil(controller.lyric)
    XCTAssertNil(controller.errorMessage)
  }

  func testLoadFailureSkipsLyric() async {
    let player = FakePlayer()
    let source = FakeSource()
    source.error = SourceRuntimeError.initFailed("boom")
    let lyrics = FakeLyrics()
    let controller = PlaybackController(player: player, sources: source, lyrics: lyrics)

    controller.play(queue: [song("a")], startingAt: 0)
    await waitUntil { controller.errorMessage != nil }

    XCTAssertTrue(lyrics.requested.isEmpty)
    XCTAssertNil(controller.lyric)
  }

  func testSingleModeRepeatsCurrentSong() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source, defaults: freshDefaults())
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.playMode = .singleLoop
    player.onNext?() // 自动 ended：单曲循环重播当前曲
    await waitUntil { player.played.count == 2 }

    XCTAssertEqual(controller.currentIndex, 0)
    XCTAssertEqual(player.played.last?.0.id, "a")
  }

  func testShuffleModePicksDifferentSong() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source, defaults: freshDefaults())
    controller.play(queue: [song("a"), song("b"), song("c")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.playMode = .random
    controller.playNext()
    await waitUntil { player.played.count == 2 }

    XCTAssertNotEqual(controller.currentIndex, 0)
    XCTAssertTrue((0..<3).contains(controller.currentIndex ?? -1))
  }

  func testPlayNextInsertsAfterCurrent() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.playNext(song("c"))
    XCTAssertEqual(controller.queue.map(\.id), ["a", "c", "b"])
    XCTAssertEqual(controller.currentIndex, 0)

    controller.playNext()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(player.played.last?.0.id, "c")
  }

  func testPlayNextMovesExistingSongWithoutDuplicating() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b"), song("c")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.playNext(song("c"))
    XCTAssertEqual(controller.queue.map(\.id), ["a", "c", "b"])
    XCTAssertEqual(controller.currentIndex, 0)
  }

  func testOnSongPlayedReportsEachSong() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    var played: [String] = []
    controller.onSongPlayed = { played.append($0.id) }

    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    controller.playNext()
    await waitUntil { player.played.count == 2 }

    XCTAssertEqual(played, ["a", "b"])
  }

  func testRemoveCurrentSongAdvances() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b"), song("c")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.removeFromQueue(at: 0)
    XCTAssertEqual(controller.queue.map(\.id), ["b", "c"])
    XCTAssertEqual(controller.currentIndex, 0)
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(player.played.last?.0.id, "b")
  }

  func testRemoveSongBeforeCurrentShiftsIndex() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b"), song("c")], startingAt: 1)
    await waitUntil { player.played.count == 1 }

    controller.removeFromQueue(at: 0)
    XCTAssertEqual(controller.queue.map(\.id), ["b", "c"])
    XCTAssertEqual(controller.currentIndex, 0)
    XCTAssertEqual(controller.current?.id, "b")
  }

  func testRemovingLastSongStopsPlayback() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.removeFromQueue(at: 0)
    XCTAssertTrue(controller.queue.isEmpty)
    XCTAssertNil(controller.currentIndex)
    XCTAssertNil(controller.current)
  }

  func testEmptyQueueDoesNothing() {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [], startingAt: 0)
    XCTAssertNil(controller.currentIndex)
    XCTAssertTrue(controller.queue.isEmpty)
  }

  func testLyricOffsetClampsAndPersists() {
    let suite = "PlaybackControllerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    let controller = PlaybackController(
      player: FakePlayer(),
      sources: FakeSource(),
      defaults: defaults
    )
    XCTAssertEqual(controller.lyricOffset, 0)

    controller.adjustLyricOffset(by: 0.5)
    XCTAssertEqual(controller.lyricOffset, 0.5, accuracy: 0.001)

    controller.adjustLyricOffset(by: 100)
    XCTAssertEqual(controller.lyricOffset, 5)

    controller.adjustLyricOffset(by: -100)
    XCTAssertEqual(controller.lyricOffset, -5)
    XCTAssertEqual(defaults.double(forKey: PlaybackController.lyricOffsetKey), -5)

    let reloaded = PlaybackController(
      player: FakePlayer(),
      sources: FakeSource(),
      defaults: defaults
    )
    XCTAssertEqual(reloaded.lyricOffset, -5)

    reloaded.resetLyricOffset()
    XCTAssertEqual(reloaded.lyricOffset, 0)
    XCTAssertEqual(defaults.double(forKey: PlaybackController.lyricOffsetKey), 0)
  }

  func testPlaySingleInsertsAfterCurrent() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource())
    controller.play(queue: [song("a"), song("b"), song("c")], startingAt: 1)
    await waitUntil { player.played.count == 1 }

    controller.playSingle(song("x"))
    await waitUntil { player.played.count == 2 }

    XCTAssertEqual(controller.queue.map(\.id), ["a", "b", "x", "c"])
    XCTAssertEqual(controller.currentIndex, 2)
    XCTAssertEqual(player.played.last?.0.id, "x")
  }

  func testPlaySingleReusesExistingQueueItem() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource())
    controller.play(queue: [song("a"), song("b"), song("c")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.playSingle(song("c"))
    await waitUntil { player.played.count == 2 }

    XCTAssertEqual(controller.queue.map(\.id), ["a", "b", "c"])
    XCTAssertEqual(controller.currentIndex, 2)
    XCTAssertEqual(player.played.last?.0.id, "c")
  }

  func testPlaySingleStartsNewQueueWhenEmpty() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource())

    controller.playSingle(song("a"))
    await waitUntil { player.played.count == 1 }

    XCTAssertEqual(controller.queue.map(\.id), ["a"])
    XCTAssertEqual(controller.currentIndex, 0)
  }

  // MARK: - S4-T4 换源：队列内原位替换

  func testReplaceSongSwapsQueueItemWithoutRestartingNonCurrent() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource())
    controller.play(queue: [song("a"), song("b"), song("c")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    let replacement = MusicInfo(id: "b2", name: "song-b2", singer: "artist", source: "kw")
    controller.replaceSong(song("b"), with: replacement)

    XCTAssertEqual(controller.queue.map(\.id), ["a", "b2", "c"])
    XCTAssertEqual(controller.currentIndex, 0)
    XCTAssertEqual(player.played.count, 1) // 非当前曲不重新加载
  }

  func testReplaceSongReloadsWhenReplacingCurrent() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource())
    controller.play(queue: [song("a"), song("b")], startingAt: 1)
    await waitUntil { player.played.count == 1 }

    let replacement = MusicInfo(id: "b2", name: "song-b2", singer: "artist", source: "kw")
    controller.replaceSong(song("b"), with: replacement)
    await waitUntil { player.played.count == 2 }

    XCTAssertEqual(controller.queue.map(\.id), ["a", "b2"])
    XCTAssertEqual(controller.currentIndex, 1)
    XCTAssertEqual(player.played.last?.0.id, "b2")
  }

  func testReplaceSongIgnoresMissingSong() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource())
    controller.play(queue: [song("a")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.replaceSong(song("x"), with: song("y"))

    XCTAssertEqual(controller.queue.map(\.id), ["a"])
    XCTAssertEqual(player.played.count, 1)
  }

  func testStoredLyricOffsetIsClampedOnLoad() {
    let suite = "PlaybackControllerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(9.0, forKey: PlaybackController.lyricOffsetKey)

    let controller = PlaybackController(
      player: FakePlayer(),
      sources: FakeSource(),
      defaults: defaults
    )
    XCTAssertEqual(controller.lyricOffset, 5)
  }

  // MARK: - S5-T1 五播放模式 + playedList

  func testPlayModeDefaultsToListLoopAndPersists() {
    let suite = "PlaybackControllerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    let controller = PlaybackController(player: FakePlayer(), sources: FakeSource(), defaults: defaults)
    XCTAssertEqual(controller.playMode, .listLoop)

    controller.playMode = .random
    XCTAssertEqual(defaults.string(forKey: "player.togglePlayMethod"), "random")

    let reloaded = PlaybackController(player: FakePlayer(), sources: FakeSource(), defaults: defaults)
    XCTAssertEqual(reloaded.playMode, .random)
  }

  func testPlayModeReadsStoredSettingOnInit() {
    let suite = "PlaybackControllerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set("singleLoop", forKey: "player.togglePlayMethod")

    let controller = PlaybackController(player: FakePlayer(), sources: FakeSource(), defaults: defaults)
    XCTAssertEqual(controller.playMode, .singleLoop)
  }

  func testPlayedListRecordsAndDedups() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    XCTAssertEqual(controller.playedList, [0])

    controller.playNext()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.playedList, [0, 1])

    controller.playNext() // listLoop 回绕到 0，去重不重复记录
    await waitUntil { player.played.count == 3 }
    XCTAssertEqual(controller.playedList, [0, 1])
  }

  func testPlayQueueClearsPlayedList() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    controller.playNext()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.playedList, [0, 1])

    controller.play(queue: [song("c"), song("d")], startingAt: 1)
    await waitUntil { player.played.count == 3 }
    XCTAssertEqual(controller.playedList, [1])
  }

  func testListModeAutoEndPausesWithoutAdvancing() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())
    controller.playMode = .list
    controller.play(queue: [song("a"), song("b")], startingAt: 1)
    await waitUntil { player.played.count == 1 }

    player.onNext?() // 自动 ended：list 末尾停止
    XCTAssertEqual(controller.currentIndex, 1)
    XCTAssertEqual(player.pauseCount, 1)
    XCTAssertEqual(player.played.count, 1)
  }

  func testNoneModeAutoEndPausesButManualWraps() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())
    controller.playMode = .none
    controller.play(queue: [song("a"), song("b")], startingAt: 1)
    await waitUntil { player.played.count == 1 }

    player.onNext?()
    XCTAssertEqual(controller.currentIndex, 1)
    XCTAssertEqual(player.pauseCount, 1)

    controller.playNext() // 手动：none 视作 listLoop 回绕
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.currentIndex, 0)
  }

  func testPreviousUsesPlayedHistoryInRandomMode() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())
    controller.playMode = .random
    controller.play(queue: [song("a"), song("b"), song("c"), song("d")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    // 手动构造历史：0 → 3 → 2（playSingle 走 loadAndPlayCurrent 记录 playedList）
    controller.playSingle(song("d"))
    await waitUntil { player.played.count == 2 }
    controller.playSingle(song("c"))
    await waitUntil { player.played.count == 3 }
    XCTAssertEqual(controller.playedList, [0, 3, 2])

    controller.playPrevious() // 历史向前：2 → 3
    await waitUntil { player.played.count == 4 }
    XCTAssertEqual(controller.currentIndex, 3)
    XCTAssertEqual(player.played.last?.0.id, "d")
  }

  // MARK: - S5-T2 倍速/音量

  func testPlaybackRateDefaultsToOneAndPersists() {
    let suite = "PlaybackControllerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: defaults)
    XCTAssertEqual(controller.playbackRate, 1)
    XCTAssertEqual(player.rate, 1)

    controller.playbackRate = 1.5
    XCTAssertEqual(defaults.double(forKey: "player.playbackRate"), 1.5)
    XCTAssertEqual(player.rate, 1.5)

    let reloaded = PlaybackController(player: FakePlayer(), sources: FakeSource(), defaults: defaults)
    XCTAssertEqual(reloaded.playbackRate, 1.5)
  }

  func testPlaybackRateClampsAndSyncsEngine() {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())

    controller.playbackRate = 5
    XCTAssertEqual(controller.playbackRate, 2)
    XCTAssertEqual(player.rate, 2)

    controller.playbackRate = 0.1
    XCTAssertEqual(controller.playbackRate, 0.6)
    XCTAssertEqual(player.rate, Float(0.6), accuracy: 0.0001)
  }

  func testVolumeDefaultsToOneClampsAndPersists() {
    let suite = "PlaybackControllerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: defaults)
    XCTAssertEqual(controller.volume, 1)
    XCTAssertEqual(player.volume, 1)

    controller.volume = 0.4
    XCTAssertEqual(defaults.double(forKey: "player.volume"), 0.4)
    XCTAssertEqual(player.volume, Float(0.4), accuracy: 0.0001)

    controller.volume = 2
    XCTAssertEqual(controller.volume, 1)
    XCTAssertEqual(player.volume, 1)

    controller.volume = -1
    XCTAssertEqual(controller.volume, 0)
    XCTAssertEqual(player.volume, 0)

    let reloaded = PlaybackController(player: FakePlayer(), sources: FakeSource(), defaults: defaults)
    XCTAssertEqual(reloaded.volume, 0)
  }

  func testStoredRateAndVolumeClampedAndAppliedOnInit() {
    let suite = "PlaybackControllerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(9.0, forKey: "player.playbackRate")
    defaults.set(0.3, forKey: "player.volume")

    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: defaults)
    XCTAssertEqual(controller.playbackRate, 2)
    XCTAssertEqual(controller.volume, 0.3)
    XCTAssertEqual(player.rate, 2)
    XCTAssertEqual(player.volume, Float(0.3), accuracy: 0.0001)
  }
}

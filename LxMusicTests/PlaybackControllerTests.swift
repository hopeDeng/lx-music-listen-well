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
  var seeks: [Double] = []
  var events: [String] = []
  var refreshedArtworkURLs: [String?] = []
  var rate: Float = 1
  var volume: Float = 1

  func play(_ music: MusicInfo, url: URL) {
    current = music
    played.append((music, url))
  }
  func restoreCurrent(_ music: MusicInfo) {
    events.append("restore:\(music.id)")
    current = music
  }
  func refreshNowPlayingArtwork(_ music: MusicInfo) {
    events.append("artwork:\(music.picUrl ?? "")")
    refreshedArtworkURLs.append(music.picUrl)
  }
  func clearCurrent() { current = nil }
  func play() { state.isPlaying = true }
  func pause() {
    state.isPlaying = false
    pauseCount += 1
  }
  func toggle() { state.isPlaying.toggle() }
  func seek(to time: Double) {
    seeks.append(time)
    state.currentTime = time
  }
}

@MainActor
private final class FakeSource: SourceURLProviding {
  var isLoaded = true
  var error: Error?
  /// 指定歌曲永远失败（模拟坏 URL）。
  var failingIDs: Set<String> = []
  /// 前 N 次请求失败后成功（模拟瞬时错误）。
  var failuresRemaining = 0
  var requested: [MusicInfo] = []

  func musicURL(for song: MusicInfo) async throws -> URL {
    requested.append(song)
    if failingIDs.contains(song.id) { throw SourceRuntimeError.initFailed("boom") }
    if failuresRemaining > 0 {
      failuresRemaining -= 1
      throw SourceRuntimeError.initFailed("transient")
    }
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
private final class FakeCoverResolver: OnlineCoverResolving {
  var resolvedURL: String?

  func url(for song: MusicInfo) async -> String? {
    resolvedURL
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

  func testHydrationRefreshesLockScreenArtwork() async throws {
    let player = FakePlayer()
    let source = FakeSource()
    let resolver = FakeCoverResolver()
    resolver.resolvedURL = "https://cover.test/a.jpg"
    let controller = PlaybackController(
      player: player,
      sources: source,
      coverResolver: resolver
    )
    let song = MusicInfo(id: "a", name: "song-a", singer: "artist", source: "kw")

    controller.play(queue: [song], startingAt: 0)
    await waitUntil {
      player.refreshedArtworkURLs.contains { $0 == "https://cover.test/a.jpg" }
    }

    XCTAssertEqual(controller.queue.first?.picUrl, "https://cover.test/a.jpg")
    XCTAssertEqual(player.current?.picUrl, "https://cover.test/a.jpg")
    XCTAssertEqual(player.refreshedArtworkURLs, ["https://cover.test/a.jpg"])
    let restoreIndex = try XCTUnwrap(player.events.firstIndex(of: "restore:a"))
    let artworkIndex = try XCTUnwrap(player.events.firstIndex(of: "artwork:https://cover.test/a.jpg"))
    XCTAssertLessThan(restoreIndex, artworkIndex)
  }

  func testHydrationWithoutResolvedCoverDoesNotRefreshLockScreenArtwork() async {
    let player = FakePlayer()
    let source = FakeSource()
    let resolver = FakeCoverResolver()
    resolver.resolvedURL = nil
    let controller = PlaybackController(
      player: player,
      sources: source,
      coverResolver: resolver
    )
    let song = MusicInfo(id: "a", name: "song-a", singer: "artist", source: "kw")

    controller.play(queue: [song], startingAt: 0)
    await waitUntil { player.events.contains("restore:a") }
    try? await Task.sleep(nanoseconds: 100_000_000)

    XCTAssertTrue(player.refreshedArtworkURLs.isEmpty)
    XCTAssertFalse(player.events.contains { $0.hasPrefix("artwork:") })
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
    let controller = PlaybackController(player: player, sources: source, defaults: freshDefaults())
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
    let defaults = freshDefaults()
    defaults.set(true, forKey: PlaybackController.isAutoCleanPlayedListKey)
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: defaults)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    controller.playNext()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.playedList, [0, 1])

    controller.play(queue: [song("c"), song("d")], startingAt: 1)
    await waitUntil { player.played.count == 3 }
    XCTAssertEqual(controller.playedList, [1])
  }

  func testPlayQueueKeepsPlayedListWhenAutoCleanDisabled() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    controller.playNext()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.playedList, [0, 1])

    controller.play(queue: [song("c"), song("d")], startingAt: 1)
    await waitUntil { player.played.count == 3 }
    XCTAssertEqual(controller.playedList, [0, 1])
  }

  func testPlayQueueClearsPlayedListWhenListChanges() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())
    controller.play(queue: [song("a"), song("b")], startingAt: 0, listID: "list-a")
    await waitUntil { player.played.count == 1 }
    controller.playNext()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.playedList, [0, 1])

    controller.play(queue: [song("c"), song("d")], startingAt: 1, listID: "list-b")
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

  // MARK: - S5-T3 错误自动切歌 / 定时退出 / 进度保存恢复

  private func savedInfo(_ defaults: UserDefaults) -> PlaybackController.SavedPlayInfo? {
    guard let data = defaults.data(forKey: PlaybackController.savedPlayInfoKey) else { return nil }
    return try? JSONDecoder().decode(PlaybackController.SavedPlayInfo.self, from: data)
  }

  func testLoadFailureRetriesOnceThenAutoNext() async {
    let player = FakePlayer()
    let source = FakeSource()
    source.failingIDs = ["a"]
    let controller = PlaybackController(
      player: player, sources: source, defaults: freshDefaults(), autoNextDelay: 0
    )
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    XCTAssertEqual(source.requested.filter { $0.id == "a" }.count, 2) // 同曲重试一次
    XCTAssertEqual(controller.currentIndex, 1)
    XCTAssertEqual(player.played.last?.0.id, "b")
    XCTAssertNil(controller.errorMessage) // 下一曲成功后错误清除
  }

  func testRetrySuccessDoesNotAutoNext() async {
    let player = FakePlayer()
    let source = FakeSource()
    source.failuresRemaining = 1
    let controller = PlaybackController(
      player: player, sources: source, defaults: freshDefaults(), autoNextDelay: 0
    )
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    try? await Task.sleep(nanoseconds: 100_000_000)

    XCTAssertEqual(source.requested.count, 2)
    XCTAssertEqual(controller.currentIndex, 0)
    XCTAssertEqual(player.played.count, 1) // 重试成功不切歌
    XCTAssertNil(controller.errorMessage)
  }

  func testTimeoutPlayedModeExitsAfterSongEnd() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())
    var now = Date()
    let timer = SleepTimer(now: { now })
    controller.configureSleepTimer(timer)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    player.state.isPlaying = true

    timer.start(minutes: 1)
    now = now.addingTimeInterval(61)
    timer.tick() // 到时：played 模式（默认 true）+ 正在播 → 不立即 pause
    XCTAssertEqual(player.pauseCount, 0)

    player.onNext?() // ended：播完退出，不切歌
    XCTAssertEqual(player.pauseCount, 1)
    XCTAssertEqual(controller.currentIndex, 0)
    XCTAssertEqual(player.played.count, 1)
    XCTAssertFalse(timer.isActive)

    player.onNext?() // 标志已清：后续 ended 正常切歌
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.currentIndex, 1)
  }

  func testTimeoutNonPlayedModePausesImmediately() async {
    let defaults = freshDefaults()
    defaults.set(false, forKey: "player.timeoutExitPlayed")
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: defaults)
    var now = Date()
    let timer = SleepTimer(now: { now })
    controller.configureSleepTimer(timer)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    player.state.isPlaying = true

    timer.start(minutes: 1)
    now = now.addingTimeInterval(61)
    timer.tick()
    XCTAssertEqual(player.pauseCount, 1) // 立即 pause

    player.onNext?() // 未置播完退出标志：ended 正常切歌
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.currentIndex, 1)
  }

  func testTimeoutWhileNotPlayingPausesImmediately() async {
    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: freshDefaults())
    var now = Date()
    let timer = SleepTimer(now: { now })
    controller.configureSleepTimer(timer)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    player.state.isPlaying = false

    timer.start(minutes: 1)
    now = now.addingTimeInterval(61)
    timer.tick() // played 模式但已暂停 → 直接退出
    XCTAssertEqual(player.pauseCount, 1)
  }

  func testSavePlayInfoWritesQueueIndexAndTime() async {
    let defaults = freshDefaults()
    defaults.set(true, forKey: "player.isSavePlayTime")
    let player = FakePlayer()
    let controller = PlaybackController(
      player: player, sources: FakeSource(), defaults: defaults, saveInterval: 0
    )
    let queue = [song("a"), song("b")]
    controller.play(queue: queue, startingAt: 1)
    await waitUntil { player.played.count == 1 }
    player.state.currentTime = 42

    await waitUntil { self.savedInfo(defaults)?.time == 42 }
    let info = savedInfo(defaults)
    XCTAssertEqual(info?.songs, queue) // 全量 MusicInfo
    XCTAssertEqual(info?.index, 1)
    XCTAssertEqual(info?.time, 42)
  }

  func testRestoreQueueIndexAndTimePaused() {
    let defaults = freshDefaults()
    defaults.set(true, forKey: "player.isSavePlayTime")
    let info = PlaybackController.SavedPlayInfo(songs: [song("a"), song("b")], index: 1, time: 42)
    defaults.set(try! JSONEncoder().encode(info), forKey: PlaybackController.savedPlayInfoKey)

    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: defaults)

    XCTAssertEqual(controller.queue.map(\.id), ["a", "b"])
    XCTAssertEqual(controller.currentIndex, 1)
    XCTAssertTrue(player.played.isEmpty) // paused：不自动加载播放
    XCTAssertFalse(player.state.isPlaying)
    XCTAssertEqual(player.seeks, [42])
  }

  func testRestoreAppliesSavedTimeWhenSongLoads() async {
    let defaults = freshDefaults()
    defaults.set(true, forKey: "player.isSavePlayTime")
    let info = PlaybackController.SavedPlayInfo(songs: [song("a"), song("b")], index: 1, time: 42)
    defaults.set(try! JSONEncoder().encode(info), forKey: PlaybackController.savedPlayInfoKey)

    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: defaults)
    controller.playSingle(song("b")) // 引擎就绪后加载恢复曲
    await waitUntil { player.played.count == 1 }

    XCTAssertEqual(player.played.last?.0.id, "b")
    XCTAssertEqual(player.seeks.last, 42) // 加载后再次 seek 到存档进度
  }

  func testRestoreArchiveWithoutSaveSetting() {
    let defaults = freshDefaults() // 无 isSavePlayTime 也应恢复
    let info = PlaybackController.SavedPlayInfo(songs: [song("a")], index: 0, time: 10)
    defaults.set(try! JSONEncoder().encode(info), forKey: PlaybackController.savedPlayInfoKey)

    let player = FakePlayer()
    let controller = PlaybackController(player: player, sources: FakeSource(), defaults: defaults)

    XCTAssertEqual(controller.queue.map(\.id), ["a"])
    XCTAssertEqual(controller.currentIndex, 0)
    XCTAssertEqual(player.current?.id, "a") // 恢复当前歌曲用于展示播放条（paused）
    XCTAssertEqual(player.seeks, [0]) // 记住进度关闭 → 从 0 开始
  }

  func testSaveWritesAndClearsArchiveWithoutSetting() async {
    let defaults = freshDefaults()
    let player = FakePlayer()
    let controller = PlaybackController(
      player: player, sources: FakeSource(), defaults: defaults, saveInterval: 0
    )
    controller.play(queue: [song("a")], startingAt: 0)
    await waitUntil { player.played.count == 1 }
    await waitUntil { self.savedInfo(defaults) != nil } // 无条件写

    controller.removeFromQueue(at: 0)
    XCTAssertNil(defaults.data(forKey: PlaybackController.savedPlayInfoKey)) // 无条件清
  }

  func testEmptyQueueClearsSavedArchive() async {
    let defaults = freshDefaults()
    defaults.set(true, forKey: "player.isSavePlayTime")
    let player = FakePlayer()
    let controller = PlaybackController(
      player: player, sources: FakeSource(), defaults: defaults, saveInterval: 0
    )
    controller.play(queue: [song("a")], startingAt: 0)
    await waitUntil { self.savedInfo(defaults) != nil }

    controller.removeFromQueue(at: 0)
    XCTAssertTrue(controller.queue.isEmpty)
    XCTAssertNil(defaults.data(forKey: PlaybackController.savedPlayInfoKey))
  }

  // MARK: - S8-T5 播放来源列表上下文

  func testPlayContextCapturesListID() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    let song = MusicInfo(id: "s1", name: "N", singer: "S", source: "kw")

    controller.play(queue: [song], startingAt: 0, listID: "love")
    XCTAssertEqual(controller.currentListID, "love")

    controller.playNext()
    XCTAssertEqual(controller.currentListID, "love")
    controller.playPrevious()
    XCTAssertEqual(controller.currentListID, "love")

    controller.play(queue: [song], startingAt: 0)
    XCTAssertNil(controller.currentListID)
  }

  private func source(_ file: String) -> String {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    return try! String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
  }

  func testPlaybackControllerHydratesCurrentCoverWithoutBlockingPlayback() {
    let s = source("LxMusic/Core/Playback/PlaybackController.swift")
    let container = source("LxMusic/App/AppContainer.swift")
    let engine = source("LxMusic/Core/Player/PlayerEngine.swift")
    let helpers = (s.components(separatedBy: "private func hydratedCover(for song: MusicInfo) async -> MusicInfo").last ?? "")
      .components(separatedBy: "private func loadAndPlayCurrent()").first ?? ""
    let load = (s.components(separatedBy: "private func loadAndPlayCurrent()").last ?? "")
      .components(separatedBy: "private func loadLyric(for song: MusicInfo)").first ?? ""
    let restore = (engine.components(separatedBy: "func restoreCurrent(_ music: MusicInfo)").last ?? "")
      .components(separatedBy: "\n  }").first ?? ""

    XCTAssertTrue(s.contains("private let coverResolver: OnlineCoverResolving"))
    XCTAssertTrue(s.contains("coverResolver: OnlineCoverResolving = NoopOnlineCoverResolver()"))
    XCTAssertTrue(container.contains("coverResolver: coverResolver"))
    XCTAssertTrue(helpers.contains("private func hydrateCurrentCover(for song: MusicInfo, at index: Int) async"))
    XCTAssertTrue(helpers.contains("trimmingCharacters(in: .whitespacesAndNewlines)"))
    XCTAssertTrue(helpers.contains("queue[index] = hydrated"))
    XCTAssertTrue(helpers.contains("player.restoreCurrent(hydrated)"))
    XCTAssertTrue(helpers.contains("if hydrated.picUrl != song.picUrl"))
    XCTAssertTrue(helpers.contains("player.refreshNowPlayingArtwork(hydrated)"))
    if let restore = helpers.range(of: "player.restoreCurrent(hydrated)"),
       let artwork = helpers.range(of: "player.refreshNowPlayingArtwork(hydrated)") {
      XCTAssertLessThan(restore.lowerBound, artwork.lowerBound)
    } else {
      XCTFail("restoreCurrent / refreshNowPlayingArtwork 片段缺失")
    }
    XCTAssertTrue(load.contains("await hydrateCurrentCover(for: song, at: index)"))
    XCTAssertFalse(restore.contains("nowPlaying.update("))
    if let play = load.range(of: "player.play(song, url: url)"),
       let seek = load.range(of: "player.seek(to: time)"),
       let lyric = load.range(of: "loadLyric(for: song)"),
       let hydration = load.range(of: "await hydrateCurrentCover(for: song, at: index)") {
      XCTAssertLessThan(play.lowerBound, seek.lowerBound)
      XCTAssertLessThan(seek.lowerBound, lyric.lowerBound)
      XCTAssertLessThan(lyric.lowerBound, hydration.lowerBound)
    } else {
      XCTFail("player.play / seek / loadLyric / hydration 片段缺失")
    }
    if let lyric = load.range(of: "loadLyric(for: song)"),
       let hydration = load.range(of: "await hydrateCurrentCover(for: song, at: index)") {
      let lyricToHydration = String(load[lyric.upperBound..<hydration.lowerBound])
      XCTAssertTrue(lyricToHydration.contains("loadingSongID = nil"))
    } else {
      XCTFail("loadLyric 或 hydration 片段缺失")
    }
  }
}

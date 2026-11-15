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

  func play(_ music: MusicInfo, url: URL) {
    current = music
    played.append((music, url))
  }
  func play() { state.isPlaying = true }
  func pause() { state.isPlaying = false }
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
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.playMode = .single
    controller.playNext()
    await waitUntil { player.played.count == 2 }

    XCTAssertEqual(controller.currentIndex, 0)
    XCTAssertEqual(player.played.last?.0.id, "a")
  }

  func testShuffleModePicksDifferentSong() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b"), song("c")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.playMode = .shuffle
    controller.playNext()
    await waitUntil { player.played.count == 2 }

    XCTAssertNotEqual(controller.currentIndex, 0)
    XCTAssertTrue((0..<3).contains(controller.currentIndex ?? -1))
  }

  func testEmptyQueueDoesNothing() {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [], startingAt: 0)
    XCTAssertNil(controller.currentIndex)
    XCTAssertTrue(controller.queue.isEmpty)
  }
}

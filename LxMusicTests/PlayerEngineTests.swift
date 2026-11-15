import XCTest
@testable import LxMusic

@MainActor
final class PlayerEngineTests: XCTestCase {
  func testInitialStateIsStopped() {
    let engine = PlayerEngine()
    XCTAssertNil(engine.current)
    XCTAssertFalse(engine.state.isPlaying)
  }

  func testPlaySetsCurrentSong() {
    let engine = PlayerEngine()
    let music = MusicInfo(
      id: "1",
      name: "song",
      singer: "artist",
      source: "kw",
      interval: nil,
      meta: [:]
    )
    let url = URL(string: "https://example.com/audio.mp3")!
    engine.play(music, url: url)
    XCTAssertEqual(engine.current, music)
    XCTAssertTrue(engine.state.isPlaying)
    engine.pause()
    XCTAssertFalse(engine.state.isPlaying)
  }
}

import XCTest
@testable import LxMusic

@MainActor
final class PlayerEngineTests: XCTestCase {
  private func source(_ file: String) -> String {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    return try! String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
  }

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

  func testNowPlayingArtworkRefreshDoesNotResetProgress() {
    let controller = source("LxMusic/Core/Player/NowPlayingController.swift")
    let engine = source("LxMusic/Core/Player/PlayerEngine.swift")
    let updateArtworkURL = (controller.components(separatedBy: "func updateArtworkURL(_ url: String?)").last ?? "")
      .components(separatedBy: "\n  }").first ?? ""
    let artworkLoad = (controller.components(separatedBy: "artworkTask = Task { [weak self] in").last ?? "")
      .components(separatedBy: "\n    }").first ?? ""
    let refreshMethod = (engine.components(separatedBy: "func refreshNowPlayingArtwork(_ music: MusicInfo)").last ?? "")
      .components(separatedBy: "\n  }").first ?? ""

    XCTAssertTrue(controller.contains("func updateArtworkURL(_ url: String?)"))
    XCTAssertFalse(updateArtworkURL.contains("refresh(elapsed:"))
    XCTAssertTrue(artworkLoad.contains("MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]"))
    XCTAssertTrue(artworkLoad.contains("info[MPMediaItemPropertyArtwork] = artwork"))
    XCTAssertFalse(artworkLoad.contains("refresh(elapsed:"))
    XCTAssertTrue(refreshMethod.contains("nowPlaying.updateArtworkURL(music.picUrl)"))
    XCTAssertFalse(refreshMethod.contains("nowPlaying.update("))
    XCTAssertFalse(refreshMethod.contains("refresh(elapsed:"))
  }
}

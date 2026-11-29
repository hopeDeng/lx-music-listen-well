import XCTest
import MediaPlayer
@testable import LxMusic

@MainActor
final class PlayerEngineTests: XCTestCase {
  private func source(_ file: String) -> String {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    return try! String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
  }

  private func systemPlaybackRate() -> Double? {
    MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPNowPlayingInfoPropertyPlaybackRate] as? Double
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

  func testPlayPauseAndResumeSyncSystemPlaybackRate() {
    let suiteName = "PlayerEngineTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let engine = PlayerEngine(defaults: defaults)
    let center = MPNowPlayingInfoCenter.default()
    center.nowPlayingInfo = nil
    defer { center.nowPlayingInfo = nil }
    let music = MusicInfo(
      id: "sync-1",
      name: "song",
      singer: "artist",
      source: "kw",
      interval: nil,
      meta: [:]
    )

    engine.play(music, url: URL(string: "https://example.com/audio.mp3")!)
    XCTAssertEqual(systemPlaybackRate(), 1.0)

    engine.pause()
    XCTAssertEqual(systemPlaybackRate(), 0.0)

    engine.play()
    XCTAssertEqual(systemPlaybackRate(), 1.0)
  }

  func testRateChangeSyncsSystemPlaybackRateWhilePlaying() {
    let suiteName = "PlayerEngineTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let engine = PlayerEngine(defaults: defaults)
    let center = MPNowPlayingInfoCenter.default()
    center.nowPlayingInfo = nil
    defer { center.nowPlayingInfo = nil }
    let music = MusicInfo(
      id: "sync-rate-1",
      name: "song",
      singer: "artist",
      source: "kw",
      interval: nil,
      meta: [:]
    )

    engine.play(music, url: URL(string: "https://example.com/audio.mp3")!)
    engine.rate = 1.5
    XCTAssertEqual(systemPlaybackRate(), 1.5)

    engine.pause()
    engine.rate = 0.75
    XCTAssertEqual(systemPlaybackRate(), 0.0)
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

  func testSoundEffectValuesMapSettingsToAudioParameters() {
    var settings = SoundEffectSettings(
      eqGains: [0, 12, 0, 0, 0, 0, 0, 0, 0, -6],
      convolutionFileName: "bright-hall.wav",
      mainGain: 18,
      sendGain: 24,
      pannerEnabled: true,
      pannerRadius: 15,
      pannerSpeed: 25,
      pitch: 1.2
    )
    settings.clamp()
    let values = SoundEffectGraphValues(settings: settings)

    XCTAssertEqual(values.eqGains, [0, 12, 0, 0, 0, 0, 0, 0, 0, -6])
    XCTAssertEqual(values.dryGain, 1.8, accuracy: 0.0001)
    XCTAssertEqual(values.wetGain, 2.4, accuracy: 0.0001)
    XCTAssertEqual(values.pitchCents, Float(1200 * log2(1.2)), accuracy: 0.01)
    XCTAssertEqual(values.panRange, 0.5, accuracy: 0.0001)
    XCTAssertEqual(values.panInterval, 0.08, accuracy: 0.0001)
    XCTAssertEqual(values.reverb, .hall)
  }

  func testPlayerEngineSubscribesToSoundEffectSettingsAndBuildsAudioGraph() {
    let engine = source("LxMusic/Core/Player/PlayerEngine.swift")
    XCTAssertTrue(engine.contains("AVAudioEngine"), "播放引擎需使用 AVAudioEngine 才能挂音效节点")
    XCTAssertTrue(engine.contains("AVAudioUnitEQ(numberOfBands:"), "需提供 10 段均衡器")
    XCTAssertTrue(engine.contains("AVAudioUnitTimePitch"), "需提供独立音调节点")
    XCTAssertTrue(engine.contains("AVAudioUnitReverb"), "需提供混响节点")
    XCTAssertTrue(engine.contains("settings.$revision"), "设置变化需实时刷新音频节点")
    XCTAssertTrue(engine.contains("applySoundEffects()"), "音效设置需应用到播放链路")

    let container = source("LxMusic/App/AppContainer.swift")
    XCTAssertTrue(container.contains("PlayerEngine(settings: settings)"),
                  "播放引擎需拿到 LxSettings 才能读取音效配置")
  }
}

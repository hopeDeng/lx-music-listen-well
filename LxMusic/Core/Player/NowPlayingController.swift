import Foundation
import MediaPlayer

@MainActor
final class NowPlayingController {
  var onPlay: (() -> Void)?
  var onPause: (() -> Void)?
  var onToggle: (() -> Void)?
  var onNext: (() -> Void)?
  var onPrevious: (() -> Void)?
  var onSeek: ((Double) -> Void)?

  private var title = ""
  private var artist = ""
  private var duration: Double = 0

  init() {
    registerCommands()
  }

  func update(title: String, artist: String, duration: Double) {
    self.title = title
    self.artist = artist
    self.duration = duration
    refresh(elapsed: 0)
  }

  func updateProgress(current: Double, duration: Double) {
    if duration > 0 { self.duration = duration }
    refresh(elapsed: current)
  }

  private func refresh(elapsed: Double) {
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: title,
      MPMediaItemPropertyArtist: artist,
      MPNowPlayingInfoPropertyPlaybackRate: 1.0,
    ]
    if duration > 0 {
      info[MPMediaItemPropertyPlaybackDuration] = duration
      info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
    }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  private func registerCommands() {
    let center = MPRemoteCommandCenter.shared()
    center.playCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onPlay?() }
      return .success
    }
    center.pauseCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onPause?() }
      return .success
    }
    center.togglePlayPauseCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onToggle?() }
      return .success
    }
    center.nextTrackCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onNext?() }
      return .success
    }
    center.previousTrackCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onPrevious?() }
      return .success
    }
    center.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let position = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      Task { @MainActor in self?.onSeek?(position.positionTime) }
      return .success
    }
  }
}

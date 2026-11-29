import Foundation
import MediaPlayer
import UIKit

@MainActor
final class NowPlayingController {
  var onPlay: (() -> Void)?
  var onPause: (() -> Void)?
  var onToggle: (() -> Void)?
  var onNext: (() -> Void)?
  var onPrevious: (() -> Void)?
  var onSeek: ((Double) -> Void)?

  private let defaults: UserDefaults
  private var title = ""
  private var artist = ""
  private var duration: Double = 0
  private var artwork: MPMediaItemArtwork?
  private var artworkURL: String?
  private var artworkTask: Task<Void, Never>?
  private var elapsed: Double = 0
  private var playbackRate: Double = 0

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    registerCommands()
  }

  func update(title: String, artist: String, duration: Double, artworkURL: String? = nil) {
    self.title = title
    self.artist = artist
    self.duration = duration
    self.artworkURL = artworkURL
    self.artwork = nil
    artworkTask?.cancel()
    refresh(elapsed: 0)
    loadArtworkIfNeeded()
  }

  func updatePlaybackState(_ isPlaying: Bool, rate: Double = 1) {
    playbackRate = isPlaying ? rate : 0
    refresh(elapsed: elapsed)
  }

  func updateArtworkURL(_ url: String?) {
    artworkURL = url
    artwork = nil
    artworkTask?.cancel()
    guard let url, !url.isEmpty else {
      var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
      info.removeValue(forKey: MPMediaItemPropertyArtwork)
      MPNowPlayingInfoCenter.default().nowPlayingInfo = info
      return
    }
    loadArtworkIfNeeded()
  }

  func updateProgress(current: Double, duration: Double) {
    if duration > 0 { self.duration = duration }
    refresh(elapsed: current)
  }

  private func refresh(elapsed: Double) {
    self.elapsed = elapsed
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: title,
      MPMediaItemPropertyArtist: artist,
      MPNowPlayingInfoPropertyPlaybackRate: playbackRate,
    ]
    if duration > 0 {
      info[MPMediaItemPropertyPlaybackDuration] = duration
      info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
    }
    if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  private func loadArtworkIfNeeded() {
    guard defaults.object(forKey: "player.isShowNotificationImage") as? Bool ?? true,
          let artworkURL,
          !artworkURL.isEmpty,
          let url = URL(string: artworkURL) else { return }
    artworkTask?.cancel()
    artworkTask = Task { [weak self] in
      guard let data = try? await URLSession.shared.data(from: url).0,
            let image = UIImage(data: data),
            !Task.isCancelled else { return }
      let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
      guard !Task.isCancelled else { return }
      self?.artwork = artwork
      var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
      info[MPMediaItemPropertyArtwork] = artwork
      MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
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

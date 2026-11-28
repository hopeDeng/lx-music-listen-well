import AVFoundation
import Combine
import Foundation

struct PlaybackState {
  var isPlaying = false
  var currentTime: Double = 0
  var duration: Double = 0
}

@MainActor
final class PlayerEngine: NSObject, ObservableObject {
  @Published private(set) var state = PlaybackState()
  @Published private(set) var current: MusicInfo?
  @Published private(set) var errorMessage: String?

  var onNext: (() -> Void)?
  var onPrevious: (() -> Void)?

  /// 倍速（对照 Android player.playbackRate）。播放中修改立即生效；
  /// 起播用 player.rate = rate 而非 play()（AVPlayer.play() 会重置 rate=1）。
  var rate: Float = 1 {
    didSet {
      guard rate != oldValue else { return }
      applyRate()
    }
  }
  /// 音量 0...1（对照 Android player.volume）。
  var volume: Float = 1 {
    didSet { player.volume = volume }
  }

  /// 播放中变速：先 pause 再 play 重建播放命令，避免二次变速后 AVPlayer
  /// 停滞（timeControlStatus 非 playing 但 isPlaying 仍 true、时间不走）；
  /// play() 内部以新 rate 起播。
  private func applyRate() {
    guard state.isPlaying else { return }
    player.pause()
    player.play()
    if player.timeControlStatus != .playing {
      player.rate = rate
    }
  }

  private let player = AVPlayer()
  private let nowPlaying: NowPlayingController
  private var timeObserver: Any?
  private var endObserver: NSObjectProtocol?

  init(defaults: UserDefaults = .standard) {
    nowPlaying = NowPlayingController(defaults: defaults)
    super.init()
    configureAudioSession()
    nowPlaying.onPlay = { [weak self] in self?.play() }
    nowPlaying.onPause = { [weak self] in self?.pause() }
    nowPlaying.onToggle = { [weak self] in self?.toggle() }
    nowPlaying.onNext = { [weak self] in self?.onNext?() }
    nowPlaying.onPrevious = { [weak self] in self?.onPrevious?() }
    nowPlaying.onSeek = { [weak self] time in self?.seek(to: time) }
    observePlayer()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleInterruption(_:)),
      name: AVAudioSession.interruptionNotification,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleRouteChange(_:)),
      name: AVAudioSession.routeChangeNotification,
      object: nil
    )
  }

  deinit {
    if let timeObserver = timeObserver {
      player.removeTimeObserver(timeObserver)
    }
    if let endObserver = endObserver {
      NotificationCenter.default.removeObserver(endObserver)
    }
  }

  func play(_ music: MusicInfo, url: URL) {
    current = music
    errorMessage = nil
    let item = AVPlayerItem(url: url)
    player.replaceCurrentItem(with: item)
    player.rate = rate
    state.isPlaying = true
    nowPlaying.update(
      title: music.name,
      artist: music.singer,
      duration: 0,
      artworkURL: music.picUrl
    )
  }

  /// 仅设置当前歌曲用于展示（恢复播放列表时调用，不加载音频、不播放）。
  func restoreCurrent(_ music: MusicInfo) {
    current = music
    errorMessage = nil
  }

  func refreshNowPlayingArtwork(_ music: MusicInfo) {
    nowPlaying.updateArtworkURL(music.picUrl)
  }

  /// 队列清空时清掉展示用的当前歌曲，播放条回到空态。
  func clearCurrent() {
    current = nil
  }

  func play() {
    guard player.currentItem != nil else { return }
    player.rate = rate
    state.isPlaying = true
  }

  func pause() {
    player.pause()
    state.isPlaying = false
  }

  func toggle() {
    if state.isPlaying {
      pause()
    } else {
      play()
    }
  }

  func seek(to time: Double) {
    player.seek(to: CMTime(seconds: time, preferredTimescale: 600))
    state.currentTime = time
  }

  private func configureAudioSession() {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playback, mode: .default)
      try session.setActive(true)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  private func observePlayer() {
    timeObserver = player.addPeriodicTimeObserver(
      forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
      queue: .main
    ) { [weak self] time in
      guard let self = self else { return }
      self.state.currentTime = time.seconds
      if let duration = self.player.currentItem?.duration.seconds, duration.isFinite {
        self.state.duration = duration
      }
      self.nowPlaying.updateProgress(current: self.state.currentTime, duration: self.state.duration)
    }

    endObserver = NotificationCenter.default.addObserver(
      forName: .AVPlayerItemDidPlayToEndTime,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.onNext?()
    }
  }

  @objc private func handleInterruption(_ notification: Notification) {
    guard let info = notification.userInfo,
          let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
      return
    }
    if type == .began {
      pause()
    } else if let optionsValue = info[AVAudioSessionInterruptionOptionKey] as? UInt {
      let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
      if options.contains(.shouldResume) {
        play()
      }
    }
  }

  @objc private func handleRouteChange(_ notification: Notification) {
    guard let reasonValue = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
          let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
      return
    }
    if reason == .oldDeviceUnavailable {
      pause()
    }
  }
}

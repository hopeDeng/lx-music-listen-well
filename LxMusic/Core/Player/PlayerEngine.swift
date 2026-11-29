import AVFoundation
import Combine
import Foundation

struct PlaybackState {
  var isPlaying = false
  var currentTime: Double = 0
  var duration: Double = 0
}

enum SoundEffectReverbKind: String, Equatable {
  case off
  case telephone
  case church
  case hall
  case cinema
  case restaurant
  case bathroom
  case room
  case stereo
  case matrix1
  case matrix2
  case cardio
  case magnetic
  case spring

  var preset: AVAudioUnitReverbPreset? {
    switch self {
    case .off: return nil
    case .telephone, .room: return .smallRoom
    case .church: return .cathedral
    case .hall: return .largeHall
    case .cinema, .restaurant: return .mediumHall
    case .bathroom: return .mediumRoom
    case .stereo, .matrix1, .matrix2: return .largeRoom
    case .cardio, .magnetic: return .mediumChamber
    case .spring: return .largeChamber
    }
  }

  static func from(fileName: String) -> SoundEffectReverbKind {
    guard !fileName.isEmpty else { return .off }
    switch fileName {
    case "filter-telephone.wav": return .telephone
    case "s2_r4_bd.wav": return .church
    case "bright-hall.wav": return .hall
    case "cinema-diningroom.wav": return .cinema
    case "dining-living-true-stereo.wav": return .restaurant
    case "living-bedroom-leveled.wav": return .bathroom
    case "spreader50-65ms.wav": return .room
    case "s3_r1_bd.wav": return .stereo
    case "matrix-reverb1.wav": return .matrix1
    case "matrix-reverb2.wav": return .matrix2
    case "cardiod-35-10-spread.wav": return .cardio
    case "tim-omni-35-10-magnetic.wav": return .magnetic
    case "feedback-spring.wav": return .spring
    default: return .hall
    }
  }
}

struct SoundEffectGraphValues: Equatable {
  let eqGains: [Float]
  let dryGain: Float
  let wetGain: Float
  let pitchCents: Float
  let rate: Float
  let panRange: Float
  let panInterval: TimeInterval
  let pannerEnabled: Bool
  let reverb: SoundEffectReverbKind

  init(settings: SoundEffectSettings, rate: Float = 1) {
    eqGains = settings.eqGains.map(Float.init)
    dryGain = Float(settings.mainGain / 10)
    wetGain = Float(settings.sendGain / 10)
    pitchCents = Float(1200 * log2(settings.pitch))
    self.rate = rate
    panRange = Float(min(max(settings.pannerRadius / 30, 0), 1))
    panInterval = TimeInterval(2 / max(settings.pannerSpeed, 1))
    pannerEnabled = settings.pannerEnabled
    reverb = SoundEffectReverbKind.from(fileName: settings.convolutionFileName)
  }
}

@MainActor
final class SoundEffectGraph {
  private let engine = AVAudioEngine()
  private let player = AVAudioPlayerNode()
  private let equalizer = AVAudioUnitEQ(numberOfBands: SoundEffectKey.eqFrequencies.count)
  private let pitch = AVAudioUnitTimePitch()
  private let dry = AVAudioMixerNode()
  private let wet = AVAudioMixerNode()
  private let reverb = AVAudioUnitReverb()
  private let panner = AVAudioMixerNode()
  private let master = AVAudioMixerNode()

  private var file: AVAudioFile?
  private var generation = 0
  private var scheduleOffset: Double = 0
  private var scheduleBaseSampleTime: AVAudioFramePosition?
  private var panTimer: Timer?
  private var panAngle: Double = 0
  private var panRange: Float = 0
  private var panInterval: TimeInterval = 0.08
  private var pannerEnabled = false

  var onFailure: (() -> Void)?

  var duration: Double {
    guard let file else { return 0 }
    return Double(file.length) / file.fileFormat.sampleRate
  }

  var currentTime: Double {
    guard file != nil else { return scheduleOffset }
    guard let lastTime = player.lastRenderTime,
          let nodeTime = player.playerTime(forNodeTime: lastTime) else { return scheduleOffset }
    if scheduleBaseSampleTime == nil {
      scheduleBaseSampleTime = nodeTime.sampleTime
    }
    let elapsed = Double(nodeTime.sampleTime - (scheduleBaseSampleTime ?? nodeTime.sampleTime))
      / nodeTime.sampleRate
    return min(max(scheduleOffset + elapsed, 0), duration)
  }

  init() {
    let nodes: [AVAudioNode] = [player, equalizer, pitch, dry, reverb, wet, panner, master]
    nodes.forEach { engine.attach($0) }
    engine.connect(player, to: equalizer, format: nil)
    engine.connect(equalizer, to: pitch, format: nil)
    engine.connect(pitch, to: dry, format: nil)
    engine.connect(pitch, to: reverb, format: nil)
    engine.connect(reverb, to: wet, format: nil)
    engine.connect(dry, to: panner, format: nil)
    engine.connect(wet, to: panner, format: nil)
    engine.connect(panner, to: master, format: nil)
    engine.connect(master, to: engine.mainMixerNode, format: nil)
    for (band, frequency) in zip(equalizer.bands, SoundEffectKey.eqFrequencies) {
      band.filterType = .parametric
      band.frequency = Float(frequency)
      band.bandwidth = 1.4
      band.gain = 0
      band.bypass = false
    }
  }

  func apply(_ values: SoundEffectGraphValues) {
    for (band, gain) in zip(equalizer.bands, values.eqGains) {
      band.gain = gain
    }
    equalizer.bypass = values.eqGains.allSatisfy { $0 == 0 }
    pitch.pitch = values.pitchCents
    pitch.rate = values.rate
    pitch.bypass = values.pitchCents == 0 && values.rate == 1
    if let preset = values.reverb.preset {
      reverb.loadFactoryPreset(preset)
    }
    reverb.wetDryMix = values.reverb == .off ? 0 : 100
    dry.outputVolume = values.dryGain
    wet.outputVolume = values.wetGain
    pannerEnabled = values.pannerEnabled
    panRange = values.panRange
    panInterval = values.panInterval
    if pannerEnabled {
      startPanTimer()
    } else {
      panTimer?.invalidate()
      panTimer = nil
      panner.pan = 0
    }
  }

  func setMasterVolume(_ value: Float) {
    master.outputVolume = min(max(value, 0), 1)
  }

  func start(file: AVAudioFile, at time: Double, completion: @escaping () -> Void) throws {
    generation += 1
    let token = generation
    self.file = file
    player.stop()
    let sampleRate = file.fileFormat.sampleRate
    let startFrame = min(max(AVAudioFramePosition(time * sampleRate), 0), file.length)
    scheduleOffset = Double(startFrame) / sampleRate
    scheduleBaseSampleTime = nil
    guard startFrame < file.length else {
      Task { @MainActor in completion() }
      return
    }
    let frameCount = AVAudioFrameCount(min(file.length - startFrame, AVAudioFramePosition(UInt32.max)))
    if !engine.isRunning {
      try engine.start()
    }
    player.scheduleSegment(
      file,
      startingFrame: startFrame,
      frameCount: frameCount,
      at: nil
    ) { [weak self] in
      Task { @MainActor in
        guard let self, self.generation == token else { return }
        completion()
      }
    }
    player.play()
    if pannerEnabled {
      startPanTimer()
    }
  }

  func pause() {
    player.pause()
    panTimer?.invalidate()
    panTimer = nil
  }

  func resume() {
    do {
      if !engine.isRunning {
        try engine.start()
      }
      player.play()
      if pannerEnabled {
        startPanTimer()
      }
    } catch {
      player.pause()
      onFailure?()
    }
  }

  func stop() {
    generation += 1
    player.stop()
    panTimer?.invalidate()
    panTimer = nil
    engine.stop()
    file = nil
    scheduleBaseSampleTime = nil
  }

  private func startPanTimer() {
    panTimer?.invalidate()
    panTimer = Timer.scheduledTimer(
      withTimeInterval: max(panInterval, 0.01),
      repeats: true
    ) { [weak self] _ in
      Task { @MainActor in
        self?.advancePan()
      }
    }
  }

  private func advancePan() {
    panAngle = (panAngle + 1).truncatingRemainder(dividingBy: 360)
    let radians = panAngle * .pi / 180
    panner.pan = Float(sin(radians)) * panRange
  }
}

enum PlaybackAudioFileResolver {
  static func resolve(_ url: URL) async throws -> URL {
    if url.isFileURL { return url }
    let (data, response) = try await URLSession.shared.data(from: url)
    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
      throw NSError(domain: "LXAudio", code: http.statusCode, userInfo: nil)
    }
    let ext = url.pathExtension.isEmpty ? "mp3" : url.pathExtension
    let destination = FileManager.default.temporaryDirectory
      .appendingPathComponent("lx-effect-\(abs(url.absoluteString.hashValue)).\(ext)")
    try data.write(to: destination, options: .atomic)
    return destination
  }
}

@MainActor
final class PlayerEngine: NSObject, ObservableObject {
  @Published private(set) var state = PlaybackState()
  @Published private(set) var current: MusicInfo?
  @Published private(set) var errorMessage: String?

  var onNext: (() -> Void)?
  var onPrevious: (() -> Void)?
  var onFailure: (() -> Void)?

  var rate: Float = 1 {
    didSet {
      guard rate != oldValue else { return }
      applyRate()
    }
  }

  var volume: Float = 1 {
    didSet {
      if isEffectPlayback {
        soundGraph?.setMasterVolume(volume)
      } else {
        avPlayer.volume = volume
      }
    }
  }

  private let settings: LxSettings
  private let avPlayer = AVPlayer()
  private let nowPlaying: NowPlayingController
  private var timeObserver: Any?
  private var endObserver: NSObjectProtocol?
  private var failureObserver: NSObjectProtocol?
  private var itemStatusObservation: NSKeyValueObservation?
  private var hasReportedFailure = false
  private var cancellables = Set<AnyCancellable>()
  private var soundGraph: SoundEffectGraph?
  private var effectFile: AVAudioFile?
  private var effectTask: Task<Void, Never>?
  private var progressTimer: Timer?
  private var lastURL: URL?
  private var pendingEffectSeekTime: Double?
  private var isEffectPlayback = false
  private(set) var appliedSoundEffects: SoundEffectGraphValues

  convenience init(defaults: UserDefaults = .standard) {
    self.init(settings: LxSettings(defaults: defaults))
  }

  init(settings: LxSettings) {
    self.settings = settings
    appliedSoundEffects = SoundEffectGraphValues(settings: SoundEffectSettings(settings: settings))
    nowPlaying = NowPlayingController(defaults: settings.backingDefaults)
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
    settings.$revision
      .receive(on: DispatchQueue.main)
      .debounce(for: .milliseconds(150), scheduler: DispatchQueue.main)
      .sink { [weak self] _ in
        self?.applySoundEffects()
      }
      .store(in: &cancellables)
    applySoundEffects()
  }

  deinit {
    if let timeObserver {
      avPlayer.removeTimeObserver(timeObserver)
    }
    if let endObserver {
      NotificationCenter.default.removeObserver(endObserver)
    }
    if let failureObserver {
      NotificationCenter.default.removeObserver(failureObserver)
    }
    itemStatusObservation?.invalidate()
    progressTimer?.invalidate()
    effectTask?.cancel()
  }

  func play(_ music: MusicInfo, url: URL) {
    current = music
    errorMessage = nil
    hasReportedFailure = false
    lastURL = url
    effectTask?.cancel()
    avPlayer.pause()
    stopEffectPlayback()
    let snapshot = SoundEffectSettings(settings: settings)
    appliedSoundEffects = SoundEffectGraphValues(settings: snapshot, rate: rate)
    isEffectPlayback = snapshot.usesEffects
    state.isPlaying = true
    if isEffectPlayback {
      prepareEffectPlayback(url: url, at: 0)
    } else {
      startAVPlayback(url: url, at: 0)
    }
    nowPlaying.update(
      title: music.name,
      artist: music.singer,
      duration: 0,
      artworkURL: music.picUrl
    )
    nowPlaying.updatePlaybackState(true, rate: Double(rate))
  }

  func restoreCurrent(_ music: MusicInfo) {
    current = music
    errorMessage = nil
    hasReportedFailure = false
  }

  func refreshNowPlayingArtwork(_ music: MusicInfo) {
    nowPlaying.updateArtworkURL(music.picUrl)
  }

  func clearCurrent() {
    current = nil
  }

  func play() {
    guard lastURL != nil, !hasReportedFailure else { return }
    if isEffectPlayback {
      soundGraph?.resume()
      startProgressTimer()
    } else {
      guard avPlayer.currentItem != nil else { return }
      avPlayer.pause()
      avPlayer.rate = rate
    }
    state.isPlaying = true
    nowPlaying.updatePlaybackState(true, rate: Double(rate))
  }

  func pause() {
    if isEffectPlayback {
      soundGraph?.pause()
      progressTimer?.invalidate()
      progressTimer = nil
    } else {
      avPlayer.pause()
    }
    state.isPlaying = false
    nowPlaying.updatePlaybackState(false)
  }

  func toggle() {
    if state.isPlaying {
      pause()
    } else {
      play()
    }
  }

  func seek(to time: Double) {
    state.currentTime = time
    if isEffectPlayback {
      guard let effectFile, let soundGraph else {
        pendingEffectSeekTime = time
        return
      }
      do {
        try soundGraph.start(file: effectFile, at: time) { [weak self] in
          guard let self, self.isEffectPlayback else { return }
          self.onNext?()
        }
        state.duration = soundGraph.duration
        if state.isPlaying {
          soundGraph.resume()
          startProgressTimer()
        }
        pendingEffectSeekTime = nil
      } catch {
        errorMessage = error.localizedDescription
      }
    } else {
      avPlayer.seek(to: CMTime(seconds: time, preferredTimescale: 600))
    }
    nowPlaying.updateProgress(current: time, duration: state.duration)
  }

  func applySoundEffects() {
    let snapshot = SoundEffectSettings(settings: settings)
    let values = SoundEffectGraphValues(settings: snapshot, rate: rate)
    appliedSoundEffects = values
    guard snapshot.usesEffects != isEffectPlayback else {
      if isEffectPlayback {
        soundGraph?.apply(values)
        soundGraph?.setMasterVolume(volume)
      }
      return
    }
    guard let url = lastURL else {
      if snapshot.usesEffects {
        soundGraph = makeSoundEffectGraph()
        soundGraph?.apply(values)
        soundGraph?.setMasterVolume(volume)
      }
      return
    }
    let wasPlaying = state.isPlaying
    let time = isEffectPlayback ? soundGraph?.currentTime ?? state.currentTime : avPlayer.currentTime().seconds
    effectTask?.cancel()
    isEffectPlayback = snapshot.usesEffects
    state.isPlaying = true
    if isEffectPlayback {
      prepareEffectPlayback(url: url, at: time)
    } else {
      stopEffectPlayback()
      startAVPlayback(url: url, at: time)
    }
    state.isPlaying = wasPlaying
    if !wasPlaying { pause() }
  }

  private func applyRate() {
    appliedSoundEffects = SoundEffectGraphValues(settings: SoundEffectSettings(settings: settings), rate: rate)
    if isEffectPlayback {
      soundGraph?.apply(appliedSoundEffects)
    } else if state.isPlaying {
      avPlayer.pause()
      avPlayer.play()
      if avPlayer.timeControlStatus != .playing {
        avPlayer.rate = rate
      }
    }
    nowPlaying.updatePlaybackState(state.isPlaying, rate: Double(rate))
  }

  private func startAVPlayback(url: URL, at time: Double) {
    itemStatusObservation?.invalidate()
    let item = AVPlayerItem(url: url)
    itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
      guard observed.status == .failed else { return }
      Task { @MainActor in
        guard let self, observed === self.avPlayer.currentItem else { return }
        self.reportFailure(observed.error?.localizedDescription)
      }
    }
    avPlayer.replaceCurrentItem(with: item)
    avPlayer.volume = volume
    if time > 0 {
      avPlayer.seek(to: CMTime(seconds: time, preferredTimescale: 600))
    }
    avPlayer.pause()
    avPlayer.rate = rate
    state.duration = 0
  }

  private func makeSoundEffectGraph() -> SoundEffectGraph {
    let graph = SoundEffectGraph()
    graph.onFailure = { [weak self] in
      self?.reportFailure("音效启动失败")
    }
    return graph
  }

  private func prepareEffectPlayback(url: URL, at time: Double) {
    effectTask = Task { @MainActor [weak self] in
      guard let self else { return }
      do {
        let localURL = try await PlaybackAudioFileResolver.resolve(url)
        guard !Task.isCancelled else { return }
        let file = try AVAudioFile(forReading: localURL)
        guard !Task.isCancelled else { return }
        self.attachEffectFile(file, at: time)
      } catch {
        guard !Task.isCancelled else { return }
        self.reportFailure(error.localizedDescription)
      }
    }
  }

  private func attachEffectFile(_ file: AVAudioFile, at time: Double) {
    let graph = soundGraph ?? makeSoundEffectGraph()
    soundGraph = graph
    effectFile = file
    graph.apply(appliedSoundEffects)
    graph.setMasterVolume(volume)
    do {
      try graph.start(file: file, at: pendingEffectSeekTime ?? time) { [weak self] in
        guard let self, self.isEffectPlayback else { return }
        self.onNext?()
      }
      pendingEffectSeekTime = nil
      state.currentTime = graph.currentTime
      state.duration = graph.duration
      nowPlaying.updateProgress(current: state.currentTime, duration: state.duration)
      if state.isPlaying {
        graph.resume()
        startProgressTimer()
      }
    } catch {
      reportFailure(error.localizedDescription)
    }
  }

  private func stopEffectPlayback() {
    effectTask?.cancel()
    effectTask = nil
    soundGraph?.stop()
    soundGraph = nil
    effectFile = nil
    pendingEffectSeekTime = nil
    progressTimer?.invalidate()
    progressTimer = nil
  }

  private func startProgressTimer() {
    progressTimer?.invalidate()
    progressTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
      Task { @MainActor in
        self?.refreshEffectProgress()
      }
    }
  }

  private func refreshEffectProgress() {
    guard isEffectPlayback, let soundGraph else { return }
    state.currentTime = soundGraph.currentTime
    state.duration = soundGraph.duration
    nowPlaying.updateProgress(current: state.currentTime, duration: state.duration)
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
    timeObserver = avPlayer.addPeriodicTimeObserver(
      forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
      queue: .main
    ) { [weak self] time in
      guard let self else { return }
      Task { @MainActor in
        guard !self.isEffectPlayback else { return }
        self.state.currentTime = time.seconds
        if let duration = self.avPlayer.currentItem?.duration.seconds, duration.isFinite {
          self.state.duration = duration
        }
        self.nowPlaying.updateProgress(current: self.state.currentTime, duration: self.state.duration)
      }
    }

    endObserver = NotificationCenter.default.addObserver(
      forName: .AVPlayerItemDidPlayToEndTime,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        guard let self, !self.isEffectPlayback else { return }
        self.onNext?()
      }
    }

    failureObserver = NotificationCenter.default.addObserver(
      forName: .AVPlayerItemFailedToPlayToEndTime,
      object: nil,
      queue: .main
    ) { [weak self] notification in
      guard let item = notification.object as? AVPlayerItem else { return }
      Task { @MainActor in
        guard let self, item === self.avPlayer.currentItem else { return }
        self.reportFailure(item.error?.localizedDescription)
      }
    }
  }

  private func reportFailure(_ message: String?) {
    guard !hasReportedFailure else { return }
    hasReportedFailure = true
    errorMessage = message ?? "playback failed"
    state.isPlaying = false
    nowPlaying.updatePlaybackState(false)
    onFailure?()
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

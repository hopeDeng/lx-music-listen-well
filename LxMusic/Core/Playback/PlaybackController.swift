import Foundation

@MainActor
protocol AudioPlaying: AnyObject {
  var current: MusicInfo? { get }
  var state: PlaybackState { get }
  var errorMessage: String? { get }
  var onNext: (() -> Void)? { get set }
  var onPrevious: (() -> Void)? { get set }

  func play(_ music: MusicInfo, url: URL)
  func play()
  func pause()
  func toggle()
  func seek(to time: Double)
}

extension PlayerEngine: AudioPlaying {}

@MainActor
protocol SourceURLProviding: AnyObject {
  var isLoaded: Bool { get }
  func musicURL(for song: MusicInfo) async throws -> URL
}

extension ScriptSourceManager: SourceURLProviding {}

@MainActor
final class PlaybackController: ObservableObject {
  @Published private(set) var queue: [MusicInfo] = []
  @Published private(set) var currentIndex: Int?
  @Published private(set) var loadingSongID: String?
  @Published var errorMessage: String?

  private let player: AudioPlaying
  private let sources: SourceURLProviding
  private var loadTask: Task<Void, Never>?

  init(player: AudioPlaying, sources: SourceURLProviding) {
    self.player = player
    self.sources = sources
    player.onNext = { [weak self] in self?.playNext() }
    player.onPrevious = { [weak self] in self?.playPrevious() }
  }

  var current: MusicInfo? {
    guard let currentIndex, queue.indices.contains(currentIndex) else { return nil }
    return queue[currentIndex]
  }

  func play(queue: [MusicInfo], startingAt index: Int) {
    guard !queue.isEmpty else { return }
    self.queue = queue
    currentIndex = min(max(index, 0), queue.count - 1)
    loadAndPlayCurrent()
  }

  func play(_ song: MusicInfo) {
    play(queue: [song], startingAt: 0)
  }

  func playNext() {
    guard !queue.isEmpty else { return }
    currentIndex = ((currentIndex ?? -1) + 1) % queue.count
    loadAndPlayCurrent()
  }

  func playPrevious() {
    guard !queue.isEmpty else { return }
    currentIndex = ((currentIndex ?? 0) - 1 + queue.count) % queue.count
    loadAndPlayCurrent()
  }

  private func loadAndPlayCurrent() {
    guard let currentIndex, queue.indices.contains(currentIndex) else { return }
    let song = queue[currentIndex]
    loadTask?.cancel()
    loadingSongID = song.id
    errorMessage = nil

    loadTask = Task { [weak self] in
      guard let self else { return }
      do {
        let url = try await sources.musicURL(for: song)
        guard !Task.isCancelled else { return }
        player.play(song, url: url)
      } catch {
        guard !Task.isCancelled else { return }
        errorMessage = error.localizedDescription
      }
      if !Task.isCancelled {
        loadingSongID = nil
      }
    }
  }
}

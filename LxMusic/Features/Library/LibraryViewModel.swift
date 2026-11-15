import Foundation

@MainActor
final class LibraryViewModel: ObservableObject {
  @Published private(set) var songs: [MusicInfo] = []
  @Published private(set) var loadingSongID: String?
  @Published var errorMessage: String?

  private let container: AppContainer
  private let sourceManager: ScriptSourceManager

  init(container: AppContainer) {
    self.container = container
    self.sourceManager = container.sourceManager
    self.songs = container.loadSongs()
    container.player.onNext = { [weak self] in self?.playNext() }
    container.player.onPrevious = { [weak self] in self?.playPrevious() }
  }

  func loadScript() async {
    await sourceManager.loadScript()
  }

  func play(_ song: MusicInfo) async {
    guard sourceManager.isLoaded else {
      errorMessage = "请先加载音源脚本"
      return
    }
    loadingSongID = song.id
    errorMessage = nil
    do {
      let url = try await sourceManager.musicURL(for: song)
      container.player.play(song, url: url)
    } catch {
      errorMessage = error.localizedDescription
    }
    loadingSongID = nil
  }

  func playNext() {
    guard let current = container.player.current,
          let index = songs.firstIndex(of: current) else { return }
    let next = songs[(index + 1) % songs.count]
    Task { await play(next) }
  }

  func playPrevious() {
    guard let current = container.player.current,
          let index = songs.firstIndex(of: current) else { return }
    let previous = songs[(index - 1 + songs.count) % songs.count]
    Task { await play(previous) }
  }
}

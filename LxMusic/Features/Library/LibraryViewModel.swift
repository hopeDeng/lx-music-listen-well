import Foundation

@MainActor
final class LibraryViewModel: ObservableObject {
  @Published private(set) var songs: [MusicInfo] = []
  @Published private(set) var loadingSongID: String?
  @Published var errorMessage: String?
  @Published private(set) var scriptName = "未加载"
  @Published private(set) var scriptError: String?
  @Published private(set) var initInfo: InitInfo?

  private let container: AppContainer
  private let preloadScript: String
  private var runtime: SourceRuntime?

  init(container: AppContainer) {
    self.container = container
    self.songs = container.loadSongs()
    self.preloadScript = container.loadPreloadScript()
    container.player.onNext = { [weak self] in self?.playNext() }
    container.player.onPrevious = { [weak self] in self?.playPrevious() }
  }

  func loadScript() async {
    do {
      let loaded: (meta: ScriptMeta, script: String)
      if let current = try container.scriptStore.loadCurrentScript() {
        loaded = current
      } else if let bundled = container.loadBundledDefaultScript() {
        let meta = try container.scriptStore.installBundledDefault(bundled, name: "内置音源")
        loaded = (meta, bundled)
      } else {
        throw SourceRuntimeError.preloadMissing
      }

      let runtime = SourceRuntime(http: container.httpClient)
      let info = try await runtime.load(
        script: loaded.script,
        meta: loaded.meta,
        preload: preloadScript
      )
      self.runtime = runtime
      self.initInfo = info
      self.scriptName = loaded.meta.name
      self.scriptError = nil
    } catch {
      self.runtime = nil
      self.initInfo = nil
      self.scriptName = "加载失败"
      self.scriptError = error.localizedDescription
    }
  }

  func play(_ song: MusicInfo) async {
    guard let runtime = runtime, let info = initInfo else {
      errorMessage = "请先加载音源脚本"
      return
    }
    guard let capability = info.sources[song.source] else {
      errorMessage = "当前音源不支持 \(song.source)"
      return
    }
    let quality = capability.qualitys.contains("128k")
      ? "128k"
      : (capability.qualitys.first ?? "128k")

    loadingSongID = song.id
    errorMessage = nil
    do {
      let url = try await runtime.musicURL(source: song.source, musicInfo: song, quality: quality)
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

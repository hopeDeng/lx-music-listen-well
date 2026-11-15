import Foundation

@MainActor
final class AppContainer: ObservableObject {
  let scriptStore = ScriptStore()
  let player = PlayerEngine()
  let httpClient = HTTPClient()
  let sourceManager: ScriptSourceManager
  lazy var playback = PlaybackController(player: player, sources: sourceManager)

  init() {
    sourceManager = ScriptSourceManager(
      scriptStore: scriptStore,
      httpClient: httpClient,
      preloadScript: Self.loadPreloadScript(),
      bundledScript: Self.loadBundledDefaultScript()
    )
  }

  func loadSongs() -> [MusicInfo] {
    guard let url = Bundle.main.url(forResource: "sample_songs", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let songs = try? JSONDecoder().decode([MusicInfo].self, from: data) else {
      return []
    }
    return songs
  }

  static func loadPreloadScript() -> String {
    guard let url = Bundle.main.url(forResource: "user-api-preload", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      return ""
    }
    return script
  }

  static func loadBundledDefaultScript() -> String? {
    guard let url = Bundle.main.url(forResource: "default-source", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      return nil
    }
    return script
  }
}

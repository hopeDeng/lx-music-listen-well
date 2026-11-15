import Foundation

@MainActor
final class AppContainer: ObservableObject {
  let scriptStore = ScriptStore()
  let player = PlayerEngine()
  let httpClient = HTTPClient()
  let sourceManager: ScriptSourceManager
  let onlineService: OnlineSourceService
  let lyricService: LyricService

  init() {
    let sourceManager = ScriptSourceManager(
      scriptStore: scriptStore,
      httpClient: httpClient,
      preloadScript: Self.loadPreloadScript(),
      bundledScript: Self.loadBundledDefaultScript()
    )
    self.sourceManager = sourceManager

    let runtime: MusicSDKCalling
    if let created = try? MusicSDKRuntime(http: httpClient) {
      runtime = created
    } else {
      runtime = UnavailableMusicSDK()
    }
    onlineService = OnlineSourceService(
      runtime: runtime,
      cache: OnlineSourceCache()
    )
    lyricService = LyricService(providers: [
      sourceManager,
      BuiltInLyricProvider(sdk: runtime),
    ])
  }

  lazy var playback = PlaybackController(
    player: player,
    sources: sourceManager,
    lyrics: lyricService
  )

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

import Foundation

@MainActor
final class AppContainer: ObservableObject {
  let scriptStore = ScriptStore()
  let player = PlayerEngine()
  let httpClient = HTTPClient()
  let sourceManager: ScriptSourceManager
  let onlineService: OnlineSourceService
  let lyricService: LyricService
  let library = UserLibraryStore()
  let favorites = FavoriteSongListStore()
  let localMusic = LocalMusicStore()
  let appearance = AppearanceSettings()
  let account = AccountStore()
  let sleepTimer = SleepTimer()
  let settings = LxSettings()
  let i18n: LxI18n
  let themeManager: LxThemeManager

  init() {
    self.i18n = LxI18n(langId: settings.string("common.langId"))
    self.themeManager = LxThemeManager(settings: settings)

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

  lazy var downloads = DownloadService(
    sources: sourceManager,
    local: localMusic,
    downloader: URLSessionFileDownloader()
  )

  let syncModeSelection = SyncModeSelection()

  lazy var versionModel = VersionCheckModel(settings: settings, i18n: i18n)

  lazy var syncClient = SyncClient(
    transport: URLSessionSyncTransport(),
    library: library,
    dislike: dislike,
    selectSyncMode: { [syncModeSelection] serverName, module in
      await syncModeSelection.select(serverName: serverName, module: module)
    }
  )

  lazy var dislike = DislikeStore(settings: settings)

  lazy var playback: PlaybackController = {
    let controller = PlaybackController(
      player: player,
      sources: LocalAwareSourceProvider(remote: sourceManager, local: localMusic),
      lyrics: lyricService,
      dislike: { [dislike] in dislike.hasDislike($0) }
    )
    controller.onSongPlayed = { [weak self] song in
      self?.library.recordRecent(song)
    }
    controller.configureSleepTimer(sleepTimer)
    return controller
  }()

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

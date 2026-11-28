import Foundation

@MainActor
final class AppContainer: ObservableObject {
  let scriptStore: ScriptStore
  let player: PlayerEngine
  let httpClient: HTTPClient
  let sourceManager: ScriptSourceManager
  let onlineService: OnlineSourceService
  let coverResolver: OnlineCoverResolving
  let lyricService: LyricService
  let library: UserLibraryStore
  let favorites: FavoriteSongListStore
  let localMusic: LocalMusicStore
  let appearance: AppearanceSettings
  let sleepTimer: SleepTimer
  let settings: LxSettings
  let i18n: LxI18n
  let themeManager: LxThemeManager

  init() {
    let settings = LxSettings()
    let scriptStore = ScriptStore()
    let httpClient = HTTPClient()
    let player = PlayerEngine(defaults: settings.backingDefaults)
    let library = UserLibraryStore()
    let favorites = FavoriteSongListStore()
    let localMusic = LocalMusicStore()
    let appearance = AppearanceSettings()
    let sleepTimer = SleepTimer()
    let i18n = LxI18n(langId: settings.string("common.langId"))
    let themeManager = LxThemeManager(settings: settings)

    let sourceManager = ScriptSourceManager(
      scriptStore: scriptStore,
      httpClient: httpClient,
      preloadScript: Self.loadPreloadScript(),
      bundledScript: Self.loadBundledDefaultScript()
    )

    let runtime: MusicSDKCalling
    if let created = try? MusicSDKRuntime(http: httpClient) {
      runtime = created
    } else {
      runtime = UnavailableMusicSDK()
    }
    let coverResolver = OnlineCoverResolver(sdk: runtime)
    let onlineService = OnlineSourceService(
      runtime: runtime,
      cache: OnlineSourceCache()
    )
    let lyricService = LyricService(providers: [
      sourceManager,
      BuiltInLyricProvider(sdk: runtime),
    ])

    self.settings = settings
    self.scriptStore = scriptStore
    self.httpClient = httpClient
    self.player = player
    self.library = library
    self.favorites = favorites
    self.localMusic = localMusic
    self.appearance = appearance
    self.sleepTimer = sleepTimer
    self.i18n = i18n
    self.themeManager = themeManager
    self.sourceManager = sourceManager
    self.onlineService = onlineService
    self.coverResolver = coverResolver
    self.lyricService = lyricService
  }

  /// 预览/测试专用构造器：所有持久化与网络依赖均隔离，不触碰 .standard、
  /// Application Support、真实 JS SDK 或真实网络。
  init(preview: Void = ()) {
    let suite = "preview.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite) ?? UserDefaults.standard
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("lx-preview-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let settings = LxSettings(defaults: defaults)
    let scriptStore = ScriptStore(directory: directory, defaults: defaults)
    let httpClient = HTTPClient(session: URLSession(configuration: .ephemeral))
    let player = PlayerEngine(defaults: settings.backingDefaults)
    let library = UserLibraryStore(directory: directory)
    let favorites = FavoriteSongListStore(directory: directory)
    let localMusic = LocalMusicStore(directory: directory)
    let appearance = AppearanceSettings(defaults: defaults)
    let sleepTimer = SleepTimer()
    let i18n = LxI18n(langId: "zh-cn")
    let themeManager = LxThemeManager(settings: settings)

    let sourceManager = ScriptSourceManager(
      scriptStore: scriptStore,
      httpClient: httpClient,
      preloadScript: "",
      bundledScript: nil,
      defaults: defaults
    )
    let runtime = UnavailableMusicSDK()
    let coverResolver = OnlineCoverResolver(sdk: runtime)
    let onlineService = OnlineSourceService(
      runtime: runtime,
      cache: OnlineSourceCache(ttl: 60)
    )
    let lyricService = LyricService(providers: [sourceManager])

    self.settings = settings
    self.scriptStore = scriptStore
    self.httpClient = httpClient
    self.player = player
    self.library = library
    self.favorites = favorites
    self.localMusic = localMusic
    self.appearance = appearance
    self.sleepTimer = sleepTimer
    self.i18n = i18n
    self.themeManager = themeManager
    self.sourceManager = sourceManager
    self.onlineService = onlineService
    self.coverResolver = coverResolver
    self.lyricService = lyricService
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
      dislike: { [dislike] in dislike.hasDislike($0) },
      coverResolver: coverResolver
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

import Foundation

@MainActor
final class ScriptSourceManager: ObservableObject {
  @Published private(set) var scriptName = "未加载"
  @Published private(set) var scriptError: String?
  @Published private(set) var initInfo: InitInfo?

  private let scriptStore: ScriptStore
  private let httpClient: HTTPRequesting
  private let preloadScript: String
  private let bundledScript: String?
  private var runtime: SourceRuntime?

  init(
    scriptStore: ScriptStore,
    httpClient: HTTPRequesting,
    preloadScript: String,
    bundledScript: String?
  ) {
    self.scriptStore = scriptStore
    self.httpClient = httpClient
    self.preloadScript = preloadScript
    self.bundledScript = bundledScript
  }

  var isLoaded: Bool { initInfo != nil }

  func loadScript() async {
    do {
      let loaded: (meta: ScriptMeta, script: String)
      if let current = try scriptStore.loadCurrentScript() {
        loaded = current
      } else if let bundled = bundledScript {
        let meta = try scriptStore.installBundledDefault(bundled, name: "内置音源")
        loaded = (meta, bundled)
      } else {
        throw SourceRuntimeError.preloadMissing
      }

      let runtime = SourceRuntime(http: httpClient)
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
      runtime = nil
      initInfo = nil
      scriptName = "加载失败"
      scriptError = error.localizedDescription
    }
  }

  func supports(_ source: String) -> Bool {
    initInfo?.sources[source] != nil
  }

  func quality(for source: String) -> String? {
    guard let qualities = initInfo?.sources[source]?.qualitys,
          !qualities.isEmpty else {
      return nil
    }
    return qualities.contains("128k") ? "128k" : qualities[0]
  }

  func rawLyric(for song: MusicInfo) async throws -> LyricPayload {
    guard let runtime, let info = initInfo else {
      throw SourceRuntimeError.initFailed("音源尚未加载")
    }
    guard let source = info.sources[song.source] else {
      throw SourceRuntimeError.sourceUnsupported(song.source)
    }
    guard source.actions.contains("lyric") else {
      throw SourceRuntimeError.actionUnsupported("lyric")
    }
    return try await runtime.lyric(source: song.source, musicInfo: song)
  }

  func musicURL(for song: MusicInfo) async throws -> URL {
    guard let runtime, let info = initInfo else {
      throw SourceRuntimeError.initFailed("音源尚未加载")
    }
    guard info.sources[song.source] != nil else {
      throw SourceRuntimeError.sourceUnsupported(song.source)
    }
    guard let quality = quality(for: song.source) else {
      throw SourceRuntimeError.initFailed("音源未提供可用音质")
    }
    return try await runtime.musicURL(
      source: song.source,
      musicInfo: song,
      quality: quality
    )
  }
}

import Foundation

struct ScriptSourceCandidate: Equatable {
  let id: String
  let name: String
  let cacheToken: String

  init(id: String, name: String, cacheToken: String = "") {
    self.id = id
    self.name = name
    self.cacheToken = cacheToken
  }
}

@MainActor
final class ScriptSourceManager: ObservableObject {
  private struct LoadedSource {
    let meta: ScriptMeta
    let runtime: SourceRuntime
    let info: InitInfo
  }

  @Published private(set) var scriptName = "未加载"
  @Published private(set) var scriptError: String?
  @Published private(set) var initInfo: InitInfo?
  @Published private(set) var loadedSourceNames: [String] = []
  @Published private(set) var failedSourceNames: [String] = []
  @Published private(set) var sourceCandidates: [ScriptSourceCandidate] = []

  static let apiURLKey = "source.apiURL"
  static let apiKeyKey = "source.apiKey"
  static let qualityKey = "player.playQuality"
  /// S5 之前的旧键，init 时迁移一次后删除。
  static let legacyQualityKey = "playback.quality"
  static let bundledScriptID = "bundled-default"

  private let scriptStore: ScriptStore
  private let httpClient: HTTPRequesting
  private let preloadScript: String
  private let bundledScript: String?
  private let defaults: UserDefaults
  private var loadedSources: [LoadedSource] = []
  private var allLoadedSources: [LoadedSource] = []
  private var loadGeneration = 0

  init(
    scriptStore: ScriptStore,
    httpClient: HTTPRequesting,
    preloadScript: String,
    bundledScript: String?,
    defaults: UserDefaults = .standard
  ) {
    self.scriptStore = scriptStore
    self.httpClient = httpClient
    self.preloadScript = preloadScript
    self.bundledScript = bundledScript
    self.defaults = defaults
    if let legacy = defaults.string(forKey: Self.legacyQualityKey) {
      if defaults.string(forKey: Self.qualityKey) == nil {
        defaults.set(legacy, forKey: Self.qualityKey)
      }
      defaults.removeObject(forKey: Self.legacyQualityKey)
    }
  }

  var apiURL: String {
    defaults.string(forKey: Self.apiURLKey) ?? ""
  }

  var apiKey: String {
    defaults.string(forKey: Self.apiKeyKey) ?? ""
  }

  /// 原始设置值（可能为兼容旧版的 "auto"），默认 Android player.playQuality="128k"。
  var preferredQuality: String {
    defaults.string(forKey: Self.qualityKey) ?? "128k"
  }

  /// 解析用所选档："auto" 兼容视作 flac24bit 起降级。
  private var selectedQuality: String {
    preferredQuality == "auto" ? "flac24bit" : preferredQuality
  }

  func updateQuality(_ value: String) {
    defaults.set(value, forKey: Self.qualityKey)
  }

  func updateServerOverride(apiURL: String, apiKey: String) {
    let url = apiURL.trimmingCharacters(in: .whitespacesAndNewlines)
    let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
    if url.isEmpty {
      defaults.removeObject(forKey: Self.apiURLKey)
    } else {
      defaults.set(url, forKey: Self.apiURLKey)
    }
    if key.isEmpty {
      defaults.removeObject(forKey: Self.apiKeyKey)
    } else {
      defaults.set(key, forKey: Self.apiKeyKey)
    }
    Task { await loadScript() }
  }

  nonisolated static func applyServerOverride(_ script: String, apiURL: String, apiKey: String) -> String {
    var result = script
    func escape(_ value: String) -> String {
      value.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "'", with: "\\'")
    }
    func replace(_ pattern: String, with replacement: String) {
      guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
      let range = NSRange(result.startIndex..., in: result)
      result = regex.stringByReplacingMatches(
        in: result,
        range: range,
        withTemplate: NSRegularExpression.escapedTemplate(for: replacement)
      )
    }
    if !apiURL.isEmpty {
      replace(#"const API_URL = ['"][^'"]*['"]"#, with: "const API_URL = '\(escape(apiURL))'")
    }
    if !apiKey.isEmpty {
      replace(#"const API_KEY = ['"][^'"]*['"]"#, with: "const API_KEY = '\(escape(apiKey))'")
    }
    return result
  }

  var isLoaded: Bool { !loadedSources.isEmpty }

  /// 是否加载了用户脚本（非内置 bundled-default）。封面页据此决定是否尝试 pic action。
  var hasUserScript: Bool {
    loadedSources.contains { $0.meta.id != Self.bundledScriptID }
  }

  /// 单选激活（S6-T5，对照 Android common.apiSource）：
  /// ""/"default"/"bundled-default" → 内置；user_api id → 该脚本。
  var activeSourceID: String {
    let raw = defaults.string(forKey: ScriptStore.apiSourceKey) ?? ""
    if raw.isEmpty || raw == "default" || raw == Self.bundledScriptID {
      return "default"
    }
    return raw
  }

  func loadScript() async {
    loadGeneration += 1
    let generation = loadGeneration

    scriptStore.migrateActiveSource(settings: defaults)

    let bundledMeta = resolveBundledMeta()
    guard let activeMeta = resolveActiveMeta() else {
      applyFailure(SourceRuntimeError.preloadMissing.localizedDescription, generation: generation)
      return
    }
    var metas: [ScriptMeta] = []
    func appendUnique(_ meta: ScriptMeta) {
      guard !metas.contains(where: { $0.id == meta.id }) else { return }
      metas.append(meta)
    }
    appendUnique(activeMeta)
    scriptStore.scripts.filter { $0.id != Self.bundledScriptID && $0.enabled }.forEach(appendUnique)
    if let bundledMeta { appendUnique(bundledMeta) }
    var loaded: [LoadedSource] = []
    var failedNames: [String] = []

    for meta in metas {
      do {
        var script = try scriptStore.script(for: meta)
        if meta.id == Self.bundledScriptID {
          script = Self.applyServerOverride(script, apiURL: apiURL, apiKey: apiKey)
        }
        let runtime = SourceRuntime(http: httpClient)
        let info = try await runtime.load(script: script, meta: meta, preload: preloadScript)
        guard generation == loadGeneration else { return }
        loaded.append(LoadedSource(meta: meta, runtime: runtime, info: info))
      } catch {
        guard generation == loadGeneration else { return }
        failedNames.append(meta.name)
      }
    }

    guard generation == loadGeneration else { return }
    allLoadedSources = loaded
    let loadedByID = Dictionary(uniqueKeysWithValues: loaded.map { ($0.meta.id, $0) })
    sourceCandidates = metas.compactMap { meta -> ScriptSourceCandidate? in
      guard loadedByID[meta.id] != nil else { return nil }
      return ScriptSourceCandidate(id: meta.id, name: meta.name, cacheToken: meta.version)
    }

    if let active = loadedByID[activeMeta.id] {
      loadedSources = [active]
      loadedSourceNames = [active.meta.name]
      failedSourceNames = failedNames
      initInfo = active.info
      scriptName = active.meta.name
      scriptError = nil
    } else {
      loadedSources = []
      loadedSourceNames = []
      failedSourceNames = failedNames.isEmpty ? [activeMeta.name] : failedNames
      initInfo = nil
      scriptName = "加载失败"
      scriptError = "\(activeMeta.name)：\(failedNames.first ?? SourceRuntimeError.preloadMissing.localizedDescription)"
    }
  }

  private func resolveActiveMeta() -> ScriptMeta? {
    if activeSourceID != "default",
       let meta = scriptStore.scripts.first(where: { $0.id == activeSourceID }) {
      if meta.enabled { return meta }
      if let enabled = scriptStore.scripts.first(where: {
        $0.id != Self.bundledScriptID && $0.enabled
      }) {
        defaults.set(enabled.id, forKey: ScriptStore.apiSourceKey)
        return enabled
      }
      defaults.set("default", forKey: ScriptStore.apiSourceKey)
      return resolveBundledMeta()
    }
    return resolveBundledMeta()
  }

  private func resolveBundledMeta() -> ScriptMeta? {
    if let existing = scriptStore.scripts.first(where: { $0.id == Self.bundledScriptID }) {
      return existing
    }
    guard let bundled = bundledScript else { return nil }
    return try? scriptStore.installBundledDefault(bundled, name: "内置音源")
  }

  private func applyFailure(_ message: String, generation: Int) {
    guard generation == loadGeneration else { return }
    loadedSources = []
    allLoadedSources = []
    sourceCandidates = []
    loadedSourceNames = []
    failedSourceNames = []
    initInfo = nil
    scriptName = "加载失败"
    scriptError = message
  }

  func supports(_ source: String) -> Bool {
    loadedSources.contains { $0.info.sources[source] != nil }
  }

  func quality(for source: String) -> String? {
    guard let loaded = loadedSources.first,
          let qualities = loaded.info.sources[source]?.qualitys else { return nil }
    return QualityResolver.resolve(selected: selectedQuality, song: nil, source: qualities)
  }

  func quality(for song: MusicInfo) -> String? {
    let available = Self.songQualities(song)
    guard let loaded = loadedSources.first,
          let qualities = loaded.info.sources[song.source]?.qualitys else { return nil }
    return QualityResolver.resolve(selected: selectedQuality, song: available, source: qualities)
  }

  /// 歌曲支持档：meta._qualitys 键即支持档；兼容旧 _types
  /// （flac24bit→flac24bit、flac/ape→flac、320k→320k、128k→128k，对照 LxQualityBadge.from）。
  static func songQualities(_ song: MusicInfo) -> [String]? {
    if let qualitys = song.meta["_qualitys"]?.objectValue {
      return Array(qualitys.keys)
    }
    if let types = song.meta["_types"]?.objectValue {
      let mapped = types.keys.compactMap { type -> String? in
        switch type {
        case "flac24bit": return "flac24bit"
        case "flac", "ape": return "flac"
        case "320k": return "320k"
        case "128k": return "128k"
        default: return nil
        }
      }
      return Array(Set(mapped))
    }
    return nil
  }

  func rawLyric(for song: MusicInfo) async throws -> LyricPayload {
    guard let sourceID = loadedSources.first?.meta.id else {
      throw SourceRuntimeError.initFailed("音源尚未加载")
    }
    return try await rawLyric(for: song, sourceID: sourceID)
  }

  func rawLyric(for song: MusicInfo, sourceID: String?) async throws -> LyricPayload {
    if let sourceID {
      return try await rawLyric(for: song, sourceID: sourceID)
    }
    return try await rawLyric(for: song)
  }

  func rawLyric(for song: MusicInfo, sourceID: String) async throws -> LyricPayload {
    guard let loaded = allLoadedSources.first(where: { $0.meta.id == sourceID }) else {
      throw SourceRuntimeError.initFailed("音源尚未加载")
    }
    guard let source = loaded.info.sources[song.source] else {
      throw SourceRuntimeError.sourceUnsupported(song.source)
    }
    guard source.actions.contains("lyric") else {
      throw SourceRuntimeError.actionUnsupported("lyric")
    }
    return try await loaded.runtime.lyric(source: song.source, musicInfo: song)
  }

  func musicURL(for song: MusicInfo) async throws -> URL {
    guard let sourceID = loadedSources.first?.meta.id else {
      throw SourceRuntimeError.initFailed("音源尚未加载")
    }
    return try await musicURL(for: song, sourceID: sourceID)
  }

  private static let qualityRetryOrder = ["128k", "320k", "flac", "flac24bit"]

  private static func higherQualities(after quality: String, in available: [String]) -> [String] {
    guard let index = qualityRetryOrder.firstIndex(of: quality) else { return [] }
    return Array(qualityRetryOrder[(index + 1)...]).filter { available.contains($0) }
  }

  private func requestMusicURL(
    for song: MusicInfo,
    loaded: LoadedSource,
    quality: String
  ) async throws -> URL {
    try await loaded.runtime.musicURL(source: song.source, musicInfo: song, quality: quality)
  }

  func musicURL(for song: MusicInfo, sourceID: String) async throws -> URL {
    guard let loaded = allLoadedSources.first(where: { $0.meta.id == sourceID }) else {
      throw SourceRuntimeError.initFailed("音源尚未加载")
    }
    guard let source = loaded.info.sources[song.source] else {
      throw SourceRuntimeError.sourceUnsupported(song.source)
    }
    guard source.actions.contains("musicUrl") else {
      throw SourceRuntimeError.qualityUnavailable
    }
    let quality = QualityResolver.resolve(
      selected: selectedQuality,
      song: Self.songQualities(song),
      source: source.qualitys
    )
    let initialURL = try await requestMusicURL(for: song, loaded: loaded, quality: quality)
    guard initialURL.pathExtension.lowercased() == "aac" else { return initialURL }

    for retryQuality in Self.higherQualities(after: quality, in: source.qualitys) {
      do {
        let url = try await requestMusicURL(for: song, loaded: loaded, quality: retryQuality)
        if url.pathExtension.lowercased() != "aac" {
          return url
        }
      } catch {
        continue
      }
    }
    throw SourceRuntimeError.qualityUnavailable
  }

  /// pic action provider（对照 Android userApi/index.ts:143-170 + preload:260-267）。
  /// 不 throw：无 pic action / 校验失败 / 超时均返回 nil，调用方回退 song.picUrl。
  /// S6-T5 单选激活：仅当前激活脚本；内置源无 pic action 时快速 nil。
  func picURL(for song: MusicInfo) async -> URL? {
    guard let sourceID = loadedSources.first?.meta.id else { return nil }
    return await picURL(for: song, sourceID: sourceID)
  }

  func picURL(for song: MusicInfo, sourceID: String) async -> URL? {
    guard let loaded = allLoadedSources.first(where: { $0.meta.id == sourceID }),
          let source = loaded.info.sources[song.source],
          source.actions.contains("pic") else { return nil }
    return try? await loaded.runtime.picURL(source: song.source, musicInfo: song)
  }
}

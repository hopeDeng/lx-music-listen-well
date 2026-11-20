import Foundation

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

  func loadScript() async {
    loadGeneration += 1
    let generation = loadGeneration

    let items: [(meta: ScriptMeta, script: String)]
    do {
      items = try scriptStore.loadScripts()
    } catch {
      applyFailure(error.localizedDescription, generation: generation)
      return
    }

    var candidates = items
    if candidates.isEmpty, let bundled = bundledScript {
      do {
        let meta = try scriptStore.installBundledDefault(bundled, name: "内置音源")
        candidates = [(meta, bundled)]
      } catch {
        applyFailure(error.localizedDescription, generation: generation)
        return
      }
    }

    guard !candidates.isEmpty else {
      applyFailure(SourceRuntimeError.preloadMissing.localizedDescription, generation: generation)
      return
    }

    var loaded: [LoadedSource] = []
    var failed: [(name: String, message: String)] = []
    for item in candidates {
      var script = item.script
      if item.meta.id == Self.bundledScriptID {
        script = Self.applyServerOverride(script, apiURL: apiURL, apiKey: apiKey)
      }
      do {
        let runtime = SourceRuntime(http: httpClient)
        let info = try await runtime.load(
          script: script,
          meta: item.meta,
          preload: preloadScript
        )
        loaded.append(LoadedSource(meta: item.meta, runtime: runtime, info: info))
      } catch {
        failed.append((item.meta.name, error.localizedDescription))
      }
    }

    guard generation == loadGeneration else { return }
    loadedSources = loaded
    loadedSourceNames = loaded.map(\.meta.name)
    failedSourceNames = failed.map(\.name)
    if let first = loaded.first {
      initInfo = first.info
      scriptName = first.meta.name
      scriptError = nil
    } else {
      initInfo = nil
      scriptName = "加载失败"
      scriptError = failed.map { "\($0.name)：\($0.message)" }.joined(separator: "\n")
    }
  }

  private func applyFailure(_ message: String, generation: Int) {
    guard generation == loadGeneration else { return }
    loadedSources = []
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
    for loaded in loadedSources {
      guard let qualities = loaded.info.sources[source]?.qualitys else { continue }
      return QualityResolver.resolve(selected: selectedQuality, song: nil, source: qualities)
    }
    return nil
  }

  func quality(for song: MusicInfo) -> String? {
    let available = Self.songQualities(song)
    for loaded in loadedSources {
      guard let qualities = loaded.info.sources[song.source]?.qualitys else { continue }
      return QualityResolver.resolve(selected: selectedQuality, song: available, source: qualities)
    }
    return nil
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
    guard !loadedSources.isEmpty else {
      throw SourceRuntimeError.initFailed("音源尚未加载")
    }
    var sourceKnown = false
    var attempted = false
    var lastError: Error?
    for loaded in loadedSources {
      guard let source = loaded.info.sources[song.source] else { continue }
      sourceKnown = true
      guard source.actions.contains("lyric") else { continue }
      attempted = true
      do {
        return try await loaded.runtime.lyric(source: song.source, musicInfo: song)
      } catch {
        lastError = error
      }
    }
    if let lastError { throw lastError }
    if !sourceKnown { throw SourceRuntimeError.sourceUnsupported(song.source) }
    if !attempted { throw SourceRuntimeError.actionUnsupported("lyric") }
    throw SourceRuntimeError.actionUnsupported("lyric")
  }

  func musicURL(for song: MusicInfo) async throws -> URL {
    guard !loadedSources.isEmpty else {
      throw SourceRuntimeError.initFailed("音源尚未加载")
    }
    let available = Self.songQualities(song)
    var sourceKnown = false
    var attempted = false
    var lastError: Error?
    for loaded in loadedSources {
      guard let source = loaded.info.sources[song.source] else { continue }
      sourceKnown = true
      guard source.actions.contains("musicUrl") else { continue }
      let quality = QualityResolver.resolve(
        selected: selectedQuality,
        song: available,
        source: source.qualitys
      )
      attempted = true
      do {
        return try await loaded.runtime.musicURL(
          source: song.source,
          musicInfo: song,
          quality: quality
        )
      } catch {
        lastError = error
      }
    }
    if let lastError { throw lastError }
    if !sourceKnown { throw SourceRuntimeError.sourceUnsupported(song.source) }
    if !attempted { throw SourceRuntimeError.qualityUnavailable }
    throw SourceRuntimeError.qualityUnavailable
  }

  /// pic action provider（对照 Android userApi/index.ts:143-170 + preload:260-267）。
  /// 不 throw：无 pic action / 校验失败 / 超时均返回 nil，调用方回退 song.picUrl。
  /// 沿用现有多源回退遍历（单选激活为 S6-T5）；内置源无 pic action 时快速 nil。
  func picURL(for song: MusicInfo) async -> URL? {
    for loaded in loadedSources {
      guard let source = loaded.info.sources[song.source],
            source.actions.contains("pic") else { continue }
      if let url = try? await loaded.runtime.picURL(source: song.source, musicInfo: song) {
        return url
      }
    }
    return nil
  }
}

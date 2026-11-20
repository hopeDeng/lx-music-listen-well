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
  static let qualityKey = "playback.quality"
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
  }

  var apiURL: String {
    defaults.string(forKey: Self.apiURLKey) ?? ""
  }

  var apiKey: String {
    defaults.string(forKey: Self.apiKeyKey) ?? ""
  }

  var preferredQuality: String {
    defaults.string(forKey: Self.qualityKey) ?? "auto"
  }

  func updateQuality(_ value: String) {
    if value == "auto" {
      defaults.removeObject(forKey: Self.qualityKey)
    } else {
      defaults.set(value, forKey: Self.qualityKey)
    }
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
      if let quality = Self.selectQuality(
        supported: qualities,
        available: nil,
        preferred: preferredQuality
      ) {
        return quality
      }
    }
    return nil
  }

  func quality(for song: MusicInfo) -> String? {
    let available = song.meta["_qualitys"]?.objectValue
      ?? song.meta["_types"]?.objectValue
    for loaded in loadedSources {
      guard let qualities = loaded.info.sources[song.source]?.qualitys else { continue }
      if let quality = Self.selectQuality(
        supported: qualities,
        available: available,
        preferred: preferredQuality
      ) {
        return quality
      }
    }
    return nil
  }

  static let qualityOrder = ["320k", "flac", "flac24bit", "128k"]

  static func selectQuality(
    supported: [String],
    available: [String: JSONValue]?,
    preferred: String = "auto"
  ) -> String? {
    guard !supported.isEmpty else { return nil }
    let usable: [String]
    if let available {
      usable = supported.filter { available[$0] != nil }
    } else {
      usable = supported
    }
    guard !usable.isEmpty else { return nil }
    if preferred != "auto", usable.contains(preferred) {
      return preferred
    }
    return qualityOrder.first { usable.contains($0) } ?? usable[0]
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
    let available = song.meta["_qualitys"]?.objectValue
      ?? song.meta["_types"]?.objectValue
    var sourceKnown = false
    var attempted = false
    var lastError: Error?
    for loaded in loadedSources {
      guard let source = loaded.info.sources[song.source] else { continue }
      sourceKnown = true
      guard source.actions.contains("musicUrl") else { continue }
      guard let quality = Self.selectQuality(
        supported: source.qualitys,
        available: available,
        preferred: preferredQuality
      ) else {
        continue
      }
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
}

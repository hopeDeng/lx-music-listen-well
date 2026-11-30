import Combine
import Foundation

struct ScriptMeta: Codable, Equatable, Identifiable {
  let id: String
  var name: String
  let description: String
  let version: String
  let author: String
  let homepage: String
  let fileName: String
  /// 是否参与候选与激活回退；apiSource 仍为单选键。
  var enabled: Bool
  /// 对照 Android UserApiInfo.allowShowUpdateAlert，默认 true。
  var allowShowUpdateAlert: Bool

  init(
    id: String,
    name: String,
    description: String,
    version: String,
    author: String,
    homepage: String,
    fileName: String,
    enabled: Bool = true,
    allowShowUpdateAlert: Bool = true
  ) {
    self.id = id
    self.name = name
    self.description = description
    self.version = version
    self.author = author
    self.homepage = homepage
    self.fileName = fileName
    self.enabled = enabled
    self.allowShowUpdateAlert = allowShowUpdateAlert
  }

  private enum CodingKeys: String, CodingKey {
    case id, name, description, version, author, homepage, fileName, enabled, allowShowUpdateAlert
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    name = try container.decode(String.self, forKey: .name)
    description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
    version = try container.decodeIfPresent(String.self, forKey: .version) ?? ""
    author = try container.decodeIfPresent(String.self, forKey: .author) ?? ""
    homepage = try container.decodeIfPresent(String.self, forKey: .homepage) ?? ""
    fileName = try container.decode(String.self, forKey: .fileName)
    enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    allowShowUpdateAlert = try container.decodeIfPresent(Bool.self, forKey: .allowShowUpdateAlert) ?? true
  }
}

enum ScriptStoreError: LocalizedError, Equatable {
  case invalidURL
  case tooLarge
  case limitReached
  case invalidScript

  var errorDescription: String? {
    switch self {
    case .invalidURL:
      return "无效的脚本 URL（需 http/https）"
    case .tooLarge:
      return "脚本文件过大"
    case .limitReached:
      return "最多可导入 20 个自定义音源脚本"
    case .invalidScript:
      return "脚本内容不是有效的 UTF-8 文本"
    }
  }
}

final class ScriptStore: ObservableObject {
  /// 单选激活键（与 LxSettings/Android common.apiSource 同键）。
  static let apiSourceKey = "common.apiSource"
  /// 对照 Android ImportBtn.tsx:36 用户脚本上限 20（不含内置）。
  static let maxUserScripts = 20
  /// 对照 Android ScriptImportOnline.tsx:101 在线脚本大小上限（iOS 裁定 9MB 字节）。
  static let maxOnlineScriptBytes = 9 * 1024 * 1024

  private let fileManager = FileManager.default
  private let directory: URL
  private let defaults: UserDefaults

  @Published private(set) var scripts: [ScriptMeta] = []

  init(directory: URL? = nil, defaults: UserDefaults = .standard) {
    let base = directory ?? fileManager
      .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("LxMusic/Sources", isDirectory: true)
    self.directory = base
    self.defaults = defaults
    try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
    load()
  }

  var directoryURL: URL { directory }

  var userScriptCount: Int {
    scripts.filter { $0.id != "bundled-default" }.count
  }

  var currentMeta: ScriptMeta? {
    scripts.first(where: \.enabled) ?? scripts.first
  }

  var enabledScripts: [ScriptMeta] {
    scripts.filter(\.enabled)
  }

  func loadCurrentScript() throws -> (meta: ScriptMeta, script: String)? {
    guard let meta = currentMeta else { return nil }
    return (meta, try script(for: meta))
  }

  func loadScripts() throws -> [(meta: ScriptMeta, script: String)] {
    scripts.filter(\.enabled).compactMap { meta in
      guard let text = try? script(for: meta) else { return nil }
      return (meta, text)
    }
  }

  @discardableResult
  func importScript(from url: URL) throws -> ScriptMeta {
    let accessing = url.startAccessingSecurityScopedResource()
    defer {
      if accessing { url.stopAccessingSecurityScopedResource() }
    }
    let script = try String(contentsOf: url, encoding: .utf8)
    guard script.utf8.count <= 8 * 1024 * 1024 else {
      throw ScriptStoreError.tooLarge
    }
    return try install(script: script, fallbackName: url.deletingPathExtension().lastPathComponent)
  }

  /// 在线导入（对照 Android ScriptImportOnline.tsx:88-107）：
  /// /^https?:\/\// 校验 + 9MB 上限 + 元数据解析入库落盘。fetch 可注入测试。
  @discardableResult
  func importOnline(
    url: String,
    fetch: (URL) async throws -> Data = ScriptStore.defaultFetch
  ) async throws -> ScriptMeta {
    guard url.range(of: #"^https?://"#, options: .regularExpression) != nil,
          let remoteURL = URL(string: url) else {
      throw ScriptStoreError.invalidURL
    }
    guard userScriptCount < Self.maxUserScripts else {
      throw ScriptStoreError.limitReached
    }
    let data = try await fetch(remoteURL)
    guard data.count <= Self.maxOnlineScriptBytes else {
      throw ScriptStoreError.tooLarge
    }
    guard let script = String(data: data, encoding: .utf8) else {
      throw ScriptStoreError.invalidScript
    }
    return try install(script: script, fallbackName: remoteURL.deletingPathExtension().lastPathComponent)
  }

  static func defaultFetch(_ url: URL) async throws -> Data {
    let (data, _) = try await URLSession.shared.data(from: url)
    return data
  }

  /// 对照 Android utils/data.ts addUserApi：id=user_api_${random3}_${ts}，上限 20。
  private func install(script: String, fallbackName: String) throws -> ScriptMeta {
    guard userScriptCount < Self.maxUserScripts else {
      throw ScriptStoreError.limitReached
    }
    let parsed = Self.parseMeta(script, fallback: fallbackName)
    let id = Self.makeUserAPIID()
    let fileName = "\(id).js"
    try script.write(to: directory.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    let meta = ScriptMeta(
      id: id,
      name: parsed.name,
      description: parsed.description,
      version: parsed.version,
      author: parsed.author,
      homepage: parsed.homepage,
      fileName: fileName,
      enabled: true
    )
    scripts.append(meta)
    persist()
    return meta
  }

  static func makeUserAPIID() -> String {
    let random3 = String(format: "%03d", Int.random(in: 0..<1000))
    let ts = Int(Date().timeIntervalSince1970 * 1000)
    return "user_api_\(random3)_\(ts)"
  }

  @discardableResult
  func installBundledDefault(_ script: String, name: String) throws -> ScriptMeta {
    let id = "bundled-default"
    if let index = scripts.firstIndex(where: { $0.id == id }) {
      let existing = scripts[index]
      try script.write(
        to: directory.appendingPathComponent(existing.fileName),
        atomically: true,
        encoding: .utf8
      )
      scripts[index].name = name
      persist()
      return scripts[index]
    }
    let fileName = "\(id).js"
    try script.write(to: directory.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    let meta = ScriptMeta(
      id: id,
      name: name,
      description: "",
      version: "",
      author: "",
      homepage: "",
      fileName: fileName,
      enabled: true
    )
    scripts.append(meta)
    persist()
    return meta
  }

  func setEnabled(_ id: String, enabled: Bool) {
    guard let index = scripts.firstIndex(where: { $0.id == id }),
          scripts[index].enabled != enabled else {
      return
    }
    scripts[index].enabled = enabled
    if !enabled, defaults.string(forKey: Self.apiSourceKey) == id {
      let fallback = scripts.first(where: {
        $0.id != ScriptSourceManager.bundledScriptID && $0.enabled
      })?.id ?? "default"
      defaults.set(fallback, forKey: Self.apiSourceKey)
    }
    persist()
  }

  func setAllowShowUpdateAlert(_ id: String, enabled: Bool) {
    guard let index = scripts.firstIndex(where: { $0.id == id }),
          scripts[index].allowShowUpdateAlert != enabled else {
      return
    }
    scripts[index].allowShowUpdateAlert = enabled
    persist()
  }

  /// 删除脚本（文件+meta）；若为当前激活源，common.apiSource 回退 "default"
  /// （对照 Android List.tsx:83-96 删除当前源回退内置）。
  func delete(id: String) {
    guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
    let meta = scripts.remove(at: index)
    try? fileManager.removeItem(at: scriptURL(meta))
    if defaults.string(forKey: Self.apiSourceKey) == id {
      defaults.set("default", forKey: Self.apiSourceKey)
    }
    persist()
  }

  /// 一次性迁移（S6-T5）：旧多启用语义 → apiSource 取首个 enabled id；
  /// 内置/无脚本 → "default"。键已存在则不覆盖。
  func migrateActiveSource(settings: UserDefaults) {
    guard settings.object(forKey: Self.apiSourceKey) == nil else { return }
    let firstEnabled = scripts.first(where: \.enabled)?.id
    let value: String
    if let firstEnabled, firstEnabled != "bundled-default" {
      value = firstEnabled
    } else {
      value = "default"
    }
    settings.set(value, forKey: Self.apiSourceKey)
  }

  func move(fromOffsets source: IndexSet, toOffset destination: Int) {
    let moving = source.map { scripts[$0] }
    var remaining = scripts
    for index in source.sorted(by: >) {
      remaining.remove(at: index)
    }
    let adjusted = destination - source.filter { $0 < destination }.count
    remaining.insert(contentsOf: moving, at: max(0, min(adjusted, remaining.count)))
    scripts = remaining
    persist()
  }

  func remove(atOffsets offsets: IndexSet) {
    for index in offsets.sorted(by: >) {
      delete(id: scripts[index].id)
    }
  }

  func remove(id: String) {
    delete(id: id)
  }

  func script(for meta: ScriptMeta) throws -> String {
    try String(contentsOf: scriptURL(meta), encoding: .utf8)
  }

  private var catalogURL: URL {
    directory.appendingPathComponent("catalog.json")
  }

  private var legacyMetaURL: URL {
    directory.appendingPathComponent("current.json")
  }

  private func scriptURL(_ meta: ScriptMeta) -> URL {
    directory.appendingPathComponent(meta.fileName)
  }

  private func load() {
    if let data = try? Data(contentsOf: catalogURL),
       let decoded = try? JSONDecoder().decode([ScriptMeta].self, from: data) {
      scripts = decoded
      return
    }
    guard let data = try? Data(contentsOf: legacyMetaURL),
          var meta = try? JSONDecoder().decode(ScriptMeta.self, from: data) else {
      return
    }
    meta.enabled = true
    scripts = [meta]
    persist()
    try? fileManager.removeItem(at: legacyMetaURL)
  }

  private func persist() {
    guard let data = try? JSONEncoder().encode(scripts) else { return }
    try? data.write(to: catalogURL, options: .atomic)
  }

  /// 元数据解析 + 截断（对照 Android utils/data.ts:526-573 matchInfo：
  /// name24/description36/author56/homepage1024/version36，超长截断并追加 "..."）。
  private static func parseMeta(
    _ script: String,
    fallback: String
  ) -> (name: String, description: String, version: String, author: String, homepage: String) {
    func value(_ key: String) -> String? {
      let pattern = "@\(key)\\s+([^\\n\\r*]+)"
      guard let regex = try? NSRegularExpression(pattern: pattern),
            let match = regex.firstMatch(in: script, range: NSRange(script.startIndex..., in: script)),
            let range = Range(match.range(at: 1), in: script) else {
        return nil
      }
      return String(script[range]).trimmingCharacters(in: .whitespaces)
    }
    func truncate(_ value: String, _ limit: Int) -> String {
      value.count > limit ? String(value.prefix(limit)) + "..." : value
    }
    return (
      truncate(value("name") ?? fallback, 24),
      truncate(value("description") ?? "", 36),
      truncate(value("version") ?? "", 36),
      truncate(value("author") ?? "", 56),
      truncate(value("homepage") ?? value("repository") ?? "", 1024)
    )
  }
}

enum SourceReorder {
  static func canReorder(in scripts: [ScriptMeta], draggingID: String) -> Bool {
    guard draggingID != ScriptSourceManager.bundledScriptID else { return false }
    return scripts.filter { $0.id != ScriptSourceManager.bundledScriptID }.count > 1
  }

  static func reorderedIDs(_ ids: [String], from source: Int, to destination: Int) -> [String] {
    guard ids.indices.contains(source),
          destination >= 0,
          destination <= ids.count else { return ids }
    var result = ids
    let id = result.remove(at: source)
    let adjusted = destination - (source < destination ? 1 : 0)
    result.insert(id, at: max(0, min(adjusted, result.count)))
    return result
  }

  static func canMove(from offsets: IndexSet, to destination: Int, in scripts: [ScriptMeta]) -> Bool {
    guard offsets.count == 1, let source = offsets.first else { return false }
    guard scripts.indices.contains(source), source > 0 else { return false }
    guard destination > 0, destination <= scripts.count else { return false }
    guard canReorder(in: scripts, draggingID: scripts[source].id) else { return false }
    let ids = scripts.map(\.id)
    return reorderedIDs(ids, from: source, to: destination) != ids
  }

  static func destinationIndex(
    in scripts: [ScriptMeta],
    draggingID: String,
    centers: [String: Double],
    y: Double
  ) -> Int? {
    let userScripts = scripts.filter { $0.id != ScriptSourceManager.bundledScriptID }
    guard userScripts.count > 1,
          userScripts.contains(where: { $0.id == draggingID }) else { return nil }
    let remaining = userScripts.filter { $0.id != draggingID }
    let before = remaining.filter { meta in
      guard let center = centers[meta.id] else { return false }
      return center < y
    }.count
    guard before < remaining.count else { return scripts.count }
    return scripts.firstIndex { $0.id == remaining[before].id }
  }
}

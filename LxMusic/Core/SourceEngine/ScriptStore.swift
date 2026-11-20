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
  var enabled: Bool

  init(
    id: String,
    name: String,
    description: String,
    version: String,
    author: String,
    homepage: String,
    fileName: String,
    enabled: Bool = true
  ) {
    self.id = id
    self.name = name
    self.description = description
    self.version = version
    self.author = author
    self.homepage = homepage
    self.fileName = fileName
    self.enabled = enabled
  }

  private enum CodingKeys: String, CodingKey {
    case id, name, description, version, author, homepage, fileName, enabled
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
  }
}

enum ScriptStoreError: LocalizedError {
  case tooLarge

  var errorDescription: String? {
    switch self {
    case .tooLarge:
      return "脚本文件过大"
    }
  }
}

final class ScriptStore: ObservableObject {
  private let fileManager = FileManager.default
  private let directory: URL

  @Published private(set) var scripts: [ScriptMeta] = []

  init(directory: URL? = nil) {
    let base = directory ?? fileManager
      .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("LxMusic/Sources", isDirectory: true)
    self.directory = base
    try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
    load()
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
    let parsed = Self.parseMeta(script, fallback: url.deletingPathExtension().lastPathComponent)
    let id = UUID().uuidString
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
    persist()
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
      let meta = scripts.remove(at: index)
      try? fileManager.removeItem(at: scriptURL(meta))
    }
    persist()
  }

  func remove(id: String) {
    guard let index = scripts.firstIndex(where: { $0.id == id }) else { return }
    remove(atOffsets: IndexSet(integer: index))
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
    return (
      value("name") ?? fallback,
      value("description") ?? "",
      value("version") ?? "",
      value("author") ?? "",
      value("repository") ?? ""
    )
  }
}

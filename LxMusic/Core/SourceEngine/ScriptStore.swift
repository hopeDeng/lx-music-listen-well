import Foundation

struct ScriptMeta: Codable, Equatable {
  let id: String
  let name: String
  let description: String
  let version: String
  let author: String
  let homepage: String
  let fileName: String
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

final class ScriptStore {
  private let fileManager = FileManager.default
  private let directory: URL

  init(directory: URL? = nil) {
    let base = directory ?? fileManager
      .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("LxMusic/Sources", isDirectory: true)
    self.directory = base
    try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
  }

  var currentMeta: ScriptMeta? {
    guard let data = try? Data(contentsOf: metaURL),
          let meta = try? JSONDecoder().decode(ScriptMeta.self, from: data) else {
      return nil
    }
    return meta
  }

  func loadCurrentScript() throws -> (meta: ScriptMeta, script: String)? {
    guard let meta = currentMeta else { return nil }
    let script = try String(contentsOf: scriptURL(meta), encoding: .utf8)
    return (meta, script)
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
      fileName: fileName
    )
    try JSONEncoder().encode(meta).write(to: metaURL, options: .atomic)
    return meta
  }

  @discardableResult
  func installBundledDefault(_ script: String, name: String) throws -> ScriptMeta {
    let id = "bundled-default"
    let fileName = "\(id).js"
    try script.write(to: directory.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    let meta = ScriptMeta(
      id: id,
      name: name,
      description: "",
      version: "",
      author: "",
      homepage: "",
      fileName: fileName
    )
    try JSONEncoder().encode(meta).write(to: metaURL, options: .atomic)
    return meta
  }

  private var metaURL: URL {
    directory.appendingPathComponent("current.json")
  }

  private func scriptURL(_ meta: ScriptMeta) -> URL {
    directory.appendingPathComponent(meta.fileName)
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

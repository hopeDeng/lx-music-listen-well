import Foundation

/// 轻量 i18n：复刻 Android lx-music-mobile 的扁平语言表（Resources/lang/*.json）。
/// 缺失键返回键本身；`{k}` 占位符用 args[k] 替换。
@MainActor
final class LxI18n: ObservableObject {
  @Published private(set) var langId: String
  private var table: [String: String] = [:]

  init(langId: String) {
    self.langId = langId
    load(langId)
  }

  func setLang(_ id: String) {
    langId = id
    load(id)
  }

  private func load(_ id: String) {
    let name = id.isEmpty ? "zh-cn" : id
    guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "lang"),
          let data = try? Data(contentsOf: url),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
      table = [:]
      return
    }
    table = obj
  }

  func t(_ key: String, _ args: [String: String] = [:]) -> String {
    var s = table[key] ?? key
    for (k, v) in args {
      s = s.replacingOccurrences(of: "{\(k)}", with: v)
    }
    return s
  }
}
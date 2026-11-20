import Foundation

final class SearchHistoryStore {
  private let key = "online.search.history"
  private let defaults: UserDefaults
  private let limit: Int

  init(defaults: UserDefaults = .standard, limit: Int = 20) {
    self.defaults = defaults
    self.limit = limit
  }

  func load() -> [String] {
    defaults.stringArray(forKey: key) ?? []
  }

  func add(_ keyword: String) {
    let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    var items = load().filter { $0 != trimmed }
    items.insert(trimmed, at: 0)
    if items.count > limit {
      items = Array(items.prefix(limit))
    }
    defaults.set(items, forKey: key)
  }

  func remove(_ keyword: String) {
    var items = load()
    items.removeAll { $0 == keyword }
    defaults.set(items, forKey: key)
  }

  func clear() {
    defaults.removeObject(forKey: key)
  }
}

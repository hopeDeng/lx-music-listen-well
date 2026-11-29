import Foundation

final class OnlineSourceCache {
  private struct Entry {
    let value: String
    let createdAt: Date
  }

  private let ttl: TimeInterval
  private let lock = NSLock()
  private var storage: [String: Entry] = [:]

  init(ttl: TimeInterval = 300) {
    self.ttl = ttl
  }

  func value(for key: String) -> String? {
    lock.lock()
    defer { lock.unlock() }
    guard let entry = storage[key] else { return nil }
    guard Date().timeIntervalSince(entry.createdAt) < ttl else {
      storage.removeValue(forKey: key)
      return nil
    }
    return entry.value
  }

  func set(_ value: String, for key: String) {
    lock.lock()
    defer { lock.unlock() }
    storage[key] = Entry(value: value, createdAt: Date())
  }

  func remove(for key: String) {
    lock.lock()
    defer { lock.unlock() }
    storage.removeValue(forKey: key)
  }

  /// 当前缓存条目数（设置页 MetaCache 组显示用）。
  var count: Int {
    lock.lock()
    defer { lock.unlock() }
    return storage.count
  }

  func removeAll() {
    lock.lock()
    defer { lock.unlock() }
    storage.removeAll()
  }
}

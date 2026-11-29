import Foundation
import SwiftUI

protocol OnlineCoverResolving {
  func url(for song: MusicInfo) async -> String?
}

struct NoopOnlineCoverResolver: OnlineCoverResolving {
  func url(for song: MusicInfo) async -> String? {
    nil
  }
}

private struct OnlineCoverResolverEnvironmentKey: EnvironmentKey {
  static let defaultValue: OnlineCoverResolving = NoopOnlineCoverResolver()
}

extension EnvironmentValues {
  var onlineCoverResolver: OnlineCoverResolving {
    get { self[OnlineCoverResolverEnvironmentKey.self] }
    set { self[OnlineCoverResolverEnvironmentKey.self] = newValue }
  }
}

private actor OnlineCoverResolverCache {
  private struct Entry {
    let value: String?
    let expiresAt: Date?
  }

  private struct TaskEntry {
    let id: UUID
    let task: Task<String?, Never>
  }

  private var values: [String: Entry] = [:]
  private var tasks: [String: TaskEntry] = [:]

  func task(
    for key: String,
    id: UUID,
    now: Date,
    make: @escaping () async -> String?
  ) -> (task: Task<String?, Never>, shouldStoreResult: Bool) {
    if let entry = values[key] {
      if let expiresAt = entry.expiresAt, expiresAt <= now {
        values[key] = nil
      } else {
        let value = entry.value
        return (Task { value }, false)
      }
    }

    if let state = tasks[key] { return (state.task, false) }

    let task = Task { await make() }
    tasks[key] = TaskEntry(id: id, task: task)
    return (task, true)
  }

  func store(value: String?, for key: String, id: UUID, expiresAt: Date?) {
    values[key] = Entry(value: value, expiresAt: expiresAt)
    if tasks[key]?.id == id { tasks[key] = nil }
  }
}

@MainActor
final class OnlineCoverResolver: OnlineCoverResolving {
  private struct Envelope: Decodable {
    let ok: Bool
    let result: JSONValue?
  }

  private let sdk: MusicSDKCalling
  private let failureTTL: TimeInterval
  private let now: () -> Date
  private let cache = OnlineCoverResolverCache()

  init(
    sdk: MusicSDKCalling,
    failureTTL: TimeInterval = 60,
    now: @escaping () -> Date = Date.init
  ) {
    self.sdk = sdk
    self.failureTTL = failureTTL
    self.now = now
  }

  func url(for song: MusicInfo) async -> String? {
    guard song.source == "kg" || song.source == "kw" else { return nil }
    if let existing = song.picUrl, hasCover(existing) { return existing }

    let key = cacheKey(for: song)
    let id = UUID()
    let lookup = await cache.task(for: key, id: id, now: now()) { [self] in
      await fetch(source: song.source, song: song)
    }
    let result = await lookup.task.value
    if lookup.shouldStoreResult {
      let expiresAt = result == nil ? now().addingTimeInterval(failureTTL) : nil
      await cache.store(value: result, for: key, id: id, expiresAt: expiresAt)
    }
    return result
  }

  private func fetch(source: String, song: MusicInfo) async -> String? {
    var payload = song.legacyObject

    if source == "kg" {
      let songmid = payload["songmid"] as? String ?? song.id
      if songmid.count == 32 {
        let audioId = payload["audioId"] as? String
          ?? songmid.split(separator: "_").first.map(String.init)
          ?? songmid
        payload["audioId"] = audioId
      }
    }

    do {
      let raw = try await sdk.call(
        source: source,
        module: "root",
        method: "getPic",
        arguments: [payload]
      )
      guard let data = raw.data(using: .utf8),
            let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
            envelope.ok,
            let url = envelope.result?.stringValue,
            url.hasPrefix("http://") || url.hasPrefix("https://") else {
        return nil
      }
      return url
    } catch {
      return nil
    }
  }

  private func cacheKey(for song: MusicInfo) -> String {
    let songmid = song.meta["songmid"]?.stringValue
      ?? song.meta["songId"]?.stringValue
      ?? song.id
    let hash = song.meta["hash"]?.stringValue ?? ""
    return "\(song.source)|\(song.id)|\(songmid)|\(hash)"
  }

  private func hasCover(_ value: String) -> Bool {
    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}

import Foundation
import Combine

/// 不喜欢规则持久化（settings 键 dislike.list），对照 Android store/dislikeList。
@MainActor
final class DislikeStore: ObservableObject {
  @Published private(set) var rules: DislikeRules
  private let settings: LxSettings
  static let key = "dislike.list"

  init(settings: LxSettings) {
    self.settings = settings
    self.rules = DislikeRules(rules: settings.string(Self.key))
  }

  func hasDislike(_ song: MusicInfo) -> Bool {
    rules.hasDislike(name: song.name, singer: song.singer)
  }

  func add(name: String, singer: String) {
    rules = rules.adding(name: name, singer: singer)
    settings.set(Self.key, rules.canonical)
  }

  func overwrite(_ text: String) {
    rules = DislikeRules(rules: text)
    settings.set(Self.key, rules.canonical)
  }
}
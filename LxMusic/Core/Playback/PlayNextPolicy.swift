import Foundation

/// 切歌策略纯函数，对照 Android `core/player/player.ts` playNext/playPrev。
/// - 自动 ended（manual=false）：listLoop 末回 0；random 过滤已播随机；list 末尾停；
///   singleLoop 重播当前；none 停。
/// - 手动（manual=true）：list/singleLoop/none 视作 listLoop；random 排除当前曲。
/// - prev：优先 playedList 历史向前，否则 random 随机 / list 首停 / 其余首回尾。
enum PlayNextPolicy {
  static func nextIndex(mode: PlayMode, count: Int, current: Int?, played: [Int], manual: Bool, randomPick: (Range<Int>) -> Int) -> Int? {
    guard count > 0 else { return nil }
    let cur = current ?? -1
    if mode == .random {
      let excluded = manual ? Set([cur]) : Set(played)
      let candidates = (0..<count).filter { !excluded.contains($0) }
      if candidates.isEmpty { return manual ? (cur + 1) % count : randomPick(0..<count) }
      return candidates[randomPick(0..<candidates.count)]
    }
    let effective: PlayMode = (manual && (mode == .list || mode == .singleLoop || mode == .none)) ? .listLoop : mode
    switch effective {
    case .singleLoop: return current
    case .none: return nil
    case .list:
      guard cur + 1 < count else { return nil }
      return cur + 1
    default: return (cur + 1) % count
    }
  }

  static func prevIndex(mode: PlayMode, count: Int, current: Int?, played: [Int], randomPick: (Range<Int>) -> Int) -> Int? {
    guard count > 0 else { return nil }
    let cur = current ?? 0
    if let pos = played.lastIndex(of: cur), pos > 0 { return played[pos - 1] }
    if mode == .random {
      let candidates = (0..<count).filter { $0 != cur }
      return candidates.isEmpty ? cur : candidates[randomPick(0..<candidates.count)]
    }
    if mode == .list { return cur > 0 ? cur - 1 : nil }
    return (cur - 1 + count) % count
  }
}
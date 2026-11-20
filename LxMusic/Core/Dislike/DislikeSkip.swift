import Foundation

enum DislikeSkip {
  /// 顺序模式以 cur 前移扫描跳过 disliked；random 以 skipped 并入 played 重选；
  /// singleLoop 自动重播当前曲（若当前曲 disliked 则停）。
  /// random 自动切歌时当前曲视为已播（对照 Android playedList 含当前曲），
  /// 并入 skipped 避免重选到刚播完的 disliked 当前曲。
  static func nextIndex(
    mode: PlayMode, count: Int, current: Int?, played: [Int], manual: Bool,
    randomPick: (Range<Int>) -> Int, isDisliked: (Int) -> Bool
  ) -> Int? {
    guard count > 0 else { return nil }
    var cur = current
    var skipped: [Int] = []
    if mode == .random, !manual, let current { skipped.append(current) }
    for _ in 0..<count {
      guard let next = PlayNextPolicy.nextIndex(
        mode: mode, count: count, current: cur,
        played: played + skipped, manual: manual, randomPick: randomPick
      ) else { return nil }
      if !isDisliked(next) { return next }
      if mode == .singleLoop && !manual { return nil }
      skipped.append(next)
      cur = next
    }
    return nil
  }
}
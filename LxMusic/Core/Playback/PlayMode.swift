import Foundation

/// 5 播放模式，对照 Android `config/constant.ts` MUSIC_TOGGLE_MODE_LIST。
/// CaseIterable 顺序即模式按钮循环序：listLoop → random → list → singleLoop → none。
enum PlayMode: String, CaseIterable {
  case listLoop, random, list, singleLoop, none

  var symbol: String {
    switch self {
    case .listLoop: return "repeat"
    case .random: return "shuffle"
    case .list: return "arrow.right"
    case .singleLoop: return "repeat.1"
    case .none: return "arrow.right.to.line"
    }
  }

  var next: PlayMode {
    let all = Self.allCases
    return all[(all.firstIndex(of: self)! + 1) % all.count]
  }
}
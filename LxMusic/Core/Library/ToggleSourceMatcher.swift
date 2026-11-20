import Foundation

/// 换源候选匹配纯逻辑，对照 Android `utils/musicSdk/index.js` findMusic 的核心规则：
/// - 歌手按 /、&、,、，、;、；、|、、、空格 分割，去标点、小写、排序去重（集合语义）
/// - 歌名去标点、小写（对照 filterStr）
/// - 时长 mm:ss / hh:mm:ss → 秒，差 ≤5s 视为接近（缺失兜底视为接近）
/// - 候选分级：0 完全匹配（歌名相等+歌手集合相等+时长接近）> 1 歌名相等+歌手交集
///   > 2 歌名包含（双向）> 3 其余；同级按源序 kw/kg/tx/wy/mg，再按输入顺序稳定排序。
/// 完整 9 级优先级 / versionChars / 专辑名匹配不做（Backlog）。
enum ToggleSourceMatcher {
  /// 源优先级顺序（对照 musicSdk sources 数组）
  static let sourceOrder = ["kw", "kg", "tx", "wy", "mg"]

  /// 歌手分割符（对照 Android singersRxp，额外按任务要求加入空格）
  private static let singerSeparators = CharacterSet(charactersIn: "/、&;,；，|")
    .union(.whitespacesAndNewlines)

  /// 歌手规范化：分割 → 去标点 → 小写 → 去重 → 排序
  static func normalizedSingers(_ singer: String) -> [String] {
    let parts = singer.components(separatedBy: singerSeparators)
    let cleaned = parts.map { filterStr($0).lowercased() }.filter { !$0.isEmpty }
    return Array(Set(cleaned)).sorted()
  }

  /// 歌名规范化：去标点/空白、小写（对照 Android filterStr + toLowerCase）
  static func normalizedName(_ name: String) -> String {
    filterStr(name).lowercased()
  }

  /// 仅保留字母/数字（含 CJK），去除标点与空白
  private static func filterStr(_ text: String) -> String {
    String(text.unicodeScalars.filter { scalar in
      CharacterSet.alphanumerics.contains(scalar)
    })
  }

  /// mm:ss / hh:mm:ss → 秒（对照 getIntv：逐段 *60 累加）；缺失/空返回 nil
  static func seconds(fromInterval interval: String?) -> Int? {
    guard let interval, !interval.isEmpty else { return nil }
    let parts = interval.split(separator: ":")
    guard !parts.isEmpty else { return nil }
    var total = 0
    var unit = 1
    for part in parts.reversed() {
      total += (Int(part.trimmingCharacters(in: .whitespaces)) ?? 0) * unit
      unit *= 60
    }
    return total
  }

  /// 时长差 ≤5s 判定；任一缺失时按 Android 兜底（fInterval||intv）视为接近
  static func isIntervalClose(_ a: String?, _ b: String?) -> Bool {
    guard let sa = seconds(fromInterval: a), let sb = seconds(fromInterval: b) else {
      return true
    }
    return abs(sa - sb) <= 5
  }

  /// 匹配分级：0 完全匹配 / 1 歌名相等+歌手交集 / 2 歌名包含 / 3 其余
  static func matchTier(target: OnlineSong, candidate: OnlineSong) -> Int {
    let targetName = normalizedName(target.name)
    let candidateName = normalizedName(candidate.name)
    let targetSingers = Set(normalizedSingers(target.singer))
    let candidateSingers = Set(normalizedSingers(candidate.singer))
    let nameEqual = !targetName.isEmpty && targetName == candidateName

    if nameEqual,
       targetSingers == candidateSingers,
       isIntervalClose(target.interval, candidate.interval) {
      return 0
    }
    if nameEqual, !targetSingers.isDisjoint(with: candidateSingers) {
      return 1
    }
    if !targetName.isEmpty, !candidateName.isEmpty,
       targetName.contains(candidateName) || candidateName.contains(targetName) {
      return 2
    }
    return 3
  }

  /// 候选排序：分级 → 源序 → 输入顺序（稳定）
  static func sorted(target: OnlineSong, candidates: [OnlineSong]) -> [OnlineSong] {
    candidates.enumerated()
      .map { offset, song in
        (
          song,
          matchTier(target: target, candidate: song),
          sourceOrder.firstIndex(of: song.source) ?? sourceOrder.count,
          offset
        )
      }
      .sorted { lhs, rhs in
        if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
        if lhs.2 != rhs.2 { return lhs.2 < rhs.2 }
        return lhs.3 < rhs.3
      }
      .map(\.0)
  }
}
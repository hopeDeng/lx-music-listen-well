import Foundation

/// 不喜欢规则解析/匹配纯逻辑，对照 Android `utils/dislikeManage.ts`。
/// 行 split `\n`；每行 split `@`（maxSplits 1）得 name/singer；
/// 各部分 `@`→`#`、lowercase、trim；name+singer→names("name@singer")；
/// 仅 name→musicNames；仅 singer→singerNames("@singer")；
/// canonical=去重保序 join `\n`。
struct DislikeRules: Equatable {
  private(set) var names: Set<String> = []
  private(set) var musicNames: Set<String> = []
  private(set) var singerNames: Set<String> = []
  private(set) var canonical: String = ""

  private static func norm(_ s: String) -> String {
    s.replacingOccurrences(of: "@", with: "#")
      .lowercased()
      .trimmingCharacters(in: .whitespaces)
  }

  init(rules: String) {
    var list: [String] = []
    for item in rules.split(separator: "\n", omittingEmptySubsequences: false) {
      if item.isEmpty { continue }
      let parts = item.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
      let name = Self.norm(String(parts[0]))
      let singer = parts.count > 1 ? Self.norm(String(parts[1])) : ""
      if !name.isEmpty {
        if !singer.isEmpty {
          let rule = "\(name)@\(singer)"
          names.insert(rule); list.append(rule)
        } else {
          musicNames.insert(name); list.append(name)
        }
      } else if !singer.isEmpty {
        singerNames.insert(singer); list.append("@\(singer)")
      }
    }
    var seen = Set<String>()
    canonical = list.filter { seen.insert($0).inserted }.joined(separator: "\n")
  }

  /// 对照 Android store/dislikeList/action.ts hasDislike：三集合精确命中。
  func hasDislike(name: String, singer: String) -> Bool {
    let n = Self.norm(name), s = Self.norm(singer)
    return musicNames.contains(n) || singerNames.contains(s) || names.contains("\(n)@\(s)")
  }

  func adding(name: String, singer: String) -> DislikeRules {
    DislikeRules(rules: canonical + "\n" + name + "@" + singer)
  }
}
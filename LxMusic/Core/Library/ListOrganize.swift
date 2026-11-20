import Foundation

// MARK: - 列表排序/去重（复刻 Android lx-music-mobile MyList/utils.ts:24-144）

enum SortField {
  case name
  case singer
  case album
  case time
  case source
}

enum SortDirection {
  case up
  case down
  case random
}

enum ListOrganize {
  /// 排序歌曲。time 解析 interval "mm:ss"→秒，nil 排前(up)/排后(down)；
  /// 文本字段用 localizedStandardCompare（对应 Android localeCompare）；random 洗牌。
  static func sort(_ songs: [MusicInfo], field: SortField, direction: SortDirection) -> [MusicInfo] {
    if direction == .random { return songs.shuffled() }
    let ascending = direction == .up
    // 附带原始下标做平局裁决，保证稳定排序（对齐 JS Array.prototype.sort）
    let sorted = songs.enumerated().sorted { lhs, rhs in
      let order = compare(lhs.element, rhs.element, field: field, ascending: ascending)
      return order == 0 ? lhs.offset < rhs.offset : order < 0
    }
    return sorted.map(\.element)
  }

  /// 重复歌曲分组：歌名小写、去括号内容（(Live)/(DJ版) 等变体）与标点后分组，
  /// 返回 count>1 的组（组内保持原顺序，组间按名排序，对齐 filterDuplicateMusic）。
  static func duplicateGroups(_ songs: [MusicInfo]) -> [[MusicInfo]] {
    var groups: [String: [MusicInfo]] = [:]
    var keys: [String] = []
    for song in songs {
      let key = normalizedKey(song.name)
      if groups[key] == nil { keys.append(key) }
      groups[key, default: []].append(song)
    }
    return keys
      .filter { (groups[$0]?.count ?? 0) > 1 }
      .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
      .compactMap { groups[$0] }
  }

  // MARK: - Private

  private static func compare(_ a: MusicInfo, _ b: MusicInfo, field: SortField, ascending: Bool) -> Int {
    switch field {
    case .name: return compareText(a.name, b.name, ascending: ascending)
    case .singer: return compareText(a.singer, b.singer, ascending: ascending)
    case .source: return compareText(a.source, b.source, ascending: ascending)
    case .album: return compareText(a.albumName, b.albumName, ascending: ascending)
    case .time:
      switch (seconds(a.interval), seconds(b.interval)) {
      case (nil, nil): return 0
      case (nil, _): return ascending ? -1 : 1
      case (_, nil): return ascending ? 1 : -1
      case let (x?, y?):
        let order = x == y ? 0 : (x < y ? -1 : 1)
        return ascending ? order : -order
      }
    }
  }

  private static func compareText(_ a: String?, _ b: String?, ascending: Bool) -> Int {
    switch (a, b) {
    case (nil, nil): return 0
    case (nil, _): return ascending ? -1 : 1
    case (_, nil): return ascending ? 1 : -1
    case let (a?, b?):
      let result = a.localizedStandardCompare(b)
      let order = result == .orderedSame ? 0 : (result == .orderedAscending ? -1 : 1)
      return ascending ? order : -order
    }
  }

  /// "mm:ss" / "h:mm:ss" → 秒；nil/空/非法返回 nil
  private static func seconds(_ interval: String?) -> Int? {
    guard let interval, !interval.isEmpty else { return nil }
    var total = 0
    for part in interval.split(separator: ":") {
      guard let value = Int(part.trimmingCharacters(in: .whitespaces)) else { return nil }
      total = total * 60 + value
    }
    return total
  }

  /// 对齐 Android variantRxp：去 (…)/（…） 括号内容
  private static let variantPattern = "(\\(|（).+(\\)|）)"
  /// 对齐 Android variantRxp2：去空白与标点
  private static let punctuationPattern = "[\\s'.,，&\"、()（）`~<>|/\\]\\[-]"

  private static func normalizedKey(_ name: String) -> String {
    let lower = name.lowercased()
    var key = lower.replacingOccurrences(of: variantPattern, with: "", options: .regularExpression)
    key = key.replacingOccurrences(of: punctuationPattern, with: "", options: .regularExpression)
    if key.isEmpty {
      // 对齐 Android：规范化后为空则退回仅去空白的小写名
      key = lower.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
    }
    return key
  }
}
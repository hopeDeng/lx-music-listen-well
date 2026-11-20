import Foundation

/// 音质徽章判定，复刻 Android `components/OnlineList/ListItem.tsx:15-30`：
/// `flac24bit` → 24bit；`flac`/`ape` → SQ；`320k` → HQ。
/// 字段兼容：Android 归一化后为 `_qualitys`；iOS musicSdk 搜索/榜单实际返回 `_types`
/// （实证 kw musicSearch：`_types: {flac:{size},320k:{size},128k:{size}}`，无 `_qualitys`）。
enum LxQualityBadge: Equatable {
  case bit24, sq, hq, none

  static func from(_ raw: [String: JSONValue]) -> LxQualityBadge {
    let q = raw["_qualitys"]?.objectValue ?? raw["_types"]?.objectValue ?? [:]
    func has(_ k: String) -> Bool {
      if let v = q[k] { return v != .null }
      return false
    }
    if has("flac24bit") { return .bit24 }
    if has("flac") || has("ape") { return .sq }
    if has("320k") { return .hq }
    return .none
  }

  var text: String {
    switch self {
    case .bit24: return "24bit"
    case .sq: return "SQ"
    case .hq: return "HQ"
    case .none: return ""
    }
  }

  var isSecondary: Bool { self == .bit24 || self == .sq }
}
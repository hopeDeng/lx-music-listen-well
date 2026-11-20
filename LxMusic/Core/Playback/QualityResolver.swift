import Foundation

/// 音质降级链，复刻 Android `core/music/utils.ts:216-230` getPlayQuality：
/// TRY_QUALITYS_LIST=['flac24bit','flac','320k']，从所选档向下找歌曲+源同时支持的档，
/// 全部不可用时回退 '128k'。song/source 支持列表为 nil 视为不限制。
enum QualityResolver {
  static let tryList = ["flac24bit", "flac", "320k"]

  static func resolve(selected: String, song: [String]?, source: [String]?) -> String {
    guard selected != "128k" else { return "128k" }
    let start = tryList.firstIndex(of: selected) ?? 0
    let chain = Array(tryList[start...]) + ["128k"]
    for quality in chain {
      if let song, !song.contains(quality) { continue }
      if let source, !source.contains(quality) { continue }
      return quality
    }
    return "128k"
  }
}
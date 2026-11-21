import Foundation

/// 复刻 M/utils/tools.ts:333-335 formatMusicName：
/// `format.replace('歌手', singer).replace('歌名', name)`，JS replace 仅首处。
enum MusicNameFormatter {
  static func format(_ template: String, name: String, singer: String) -> String {
    var result = template
    if let range = result.range(of: "歌手") {
      result.replaceSubrange(range, with: singer)
    }
    if let range = result.range(of: "歌名") {
      result.replaceSubrange(range, with: name)
    }
    return result
  }

  static func title(template: String, song: MusicInfo) -> String {
    guard !song.id.isEmpty else { return "" }
    if song.singer.isEmpty { return song.name }
    return format(template, name: song.name, singer: song.singer)
  }
}

import Foundation

/// 歌词激活行定位（对照 Android `plugins/lyric` useLrcPlay：
/// 当前时间 + offset 落在 [line.time, next.time) 的行即激活行）。
/// lines 须按 time 升序（LyricParser 已排序）；二分查找最后一个 time <= t 的行。
enum LyricIndex {
  static func activeIndex(lines: [LyricLine], time: TimeInterval, offset: TimeInterval) -> Int? {
    guard !lines.isEmpty else { return nil }
    let target = time + offset
    guard target >= lines[0].time else { return nil }
    var low = 0
    var high = lines.count - 1
    while low < high {
      let mid = (low + high + 1) / 2
      if lines[mid].time <= target {
        low = mid
      } else {
        high = mid - 1
      }
    }
    return low
  }
}
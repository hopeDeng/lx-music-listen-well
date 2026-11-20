import XCTest
@testable import LxMusic

/// 换源候选匹配纯逻辑测试，对照 Android `utils/musicSdk/index.js` findMusic 的核心规则：
/// 歌手分割排序去标点小写、时长 mm:ss 解析差≤5s、完全匹配 > 歌名相等+歌手交集 > 歌名包含，
/// 同级按源序 kw/kg/tx/wy/mg。（完整 9 级优先级 / versionChars 记 Backlog）
final class ToggleSourceMatcherTests: XCTestCase {
  private func song(
    _ name: String,
    singer: String,
    interval: String? = "04:00",
    source: String = "kw"
  ) -> OnlineSong {
    var raw: [String: JSONValue] = [
      "name": .string(name),
      "singer": .string(singer),
      "songmid": .string("\(source)-\(name)-\(singer)"),
    ]
    if let interval { raw["interval"] = .string(interval) }
    return OnlineSong(raw: raw, fallbackSource: source)
  }

  // MARK: - 歌手规范化

  func testSingerNormalizationSplitsSortsAndLowercases() {
    let a = ToggleSourceMatcher.normalizedSingers("周杰伦/费玉清")
    let b = ToggleSourceMatcher.normalizedSingers("费玉清 & 周杰伦")
    XCTAssertEqual(a, b)
    XCTAssertEqual(a, ["周杰伦", "费玉清"].sorted())
  }

  func testSingerNormalizationMixedSeparatorsPunctuationAndDedupe() {
    // 逗号/&/空格 分割，去标点，小写，去重
    XCTAssertEqual(
      ToggleSourceMatcher.normalizedSingers("Jay!, jay & MAY"),
      ["jay", "may"]
    )
    XCTAssertEqual(
      ToggleSourceMatcher.normalizedSingers("A、B；C,D，E|F G"),
      ["a", "b", "c", "d", "e", "f", "g"]
    )
    XCTAssertEqual(ToggleSourceMatcher.normalizedSingers(""), [])
  }

  // MARK: - 歌名规范化

  func testNameNormalizationStripsPunctuationAndLowercases() {
    XCTAssertEqual(
      ToggleSourceMatcher.normalizedName("Hello, World! (Live)"),
      "helloworldlive"
    )
    XCTAssertEqual(ToggleSourceMatcher.normalizedName("千里之外"), "千里之外")
  }

  // MARK: - 时长解析与接近判定

  func testIntervalParsing() {
    XCTAssertEqual(ToggleSourceMatcher.seconds(fromInterval: "03:45"), 225)
    XCTAssertEqual(ToggleSourceMatcher.seconds(fromInterval: "01:02:03"), 3723)
    XCTAssertEqual(ToggleSourceMatcher.seconds(fromInterval: "00:00"), 0)
    XCTAssertNil(ToggleSourceMatcher.seconds(fromInterval: nil))
    XCTAssertNil(ToggleSourceMatcher.seconds(fromInterval: ""))
  }

  func testIntervalCloseWithinFiveSeconds() {
    XCTAssertTrue(ToggleSourceMatcher.isIntervalClose("04:00", "04:05"))
    XCTAssertTrue(ToggleSourceMatcher.isIntervalClose("04:05", "04:00"))
    XCTAssertFalse(ToggleSourceMatcher.isIntervalClose("04:00", "04:06"))
    // 缺失时长按 Android 兜底视为接近
    XCTAssertTrue(ToggleSourceMatcher.isIntervalClose(nil, "04:00"))
    XCTAssertTrue(ToggleSourceMatcher.isIntervalClose("04:00", nil))
  }

  // MARK: - 候选排序

  func testExactMatchRanksAboveSingerIntersectAboveNameContains() {
    let target = song("千里之外", singer: "周杰伦/费玉清", interval: "04:00", source: "kw")
    let exact = song("千里之外", singer: "费玉清&周杰伦", interval: "04:03", source: "tx")
    let intersect = song("千里之外", singer: "周杰伦", interval: "04:30", source: "wy")
    let contains = song("千里之外 (Live)", singer: "周杰伦/费玉清", interval: "04:00", source: "kg")

    let sorted = ToggleSourceMatcher.sorted(
      target: target,
      candidates: [contains, intersect, exact]
    )
    XCTAssertEqual(sorted.map(\.source), ["tx", "wy", "kg"])
  }

  func testSameTierOrderedBySourceOrder() {
    let target = song("千里之外", singer: "周杰伦", interval: "04:00", source: "wy")
    let mg = song("千里之外", singer: "周杰伦", interval: "04:00", source: "mg")
    let tx = song("千里之外", singer: "周杰伦", interval: "04:01", source: "tx")
    let kw = song("千里之外", singer: "周杰伦", interval: "04:02", source: "kw")

    let sorted = ToggleSourceMatcher.sorted(target: target, candidates: [mg, tx, kw])
    XCTAssertEqual(sorted.map(\.source), ["kw", "tx", "mg"])
  }

  func testNameContainsMatchesBothDirections() {
    let target = song("千里之外", singer: "周杰伦", source: "kw")
    let longer = song("千里之外情歌", singer: "周杰伦", source: "kg")
    XCTAssertEqual(ToggleSourceMatcher.matchTier(target: target, candidate: longer), 2)

    let liveTarget = song("千里之外 (Live)", singer: "周杰伦", source: "kw")
    let shorter = song("千里之外", singer: "周杰伦", source: "tx")
    XCTAssertEqual(ToggleSourceMatcher.matchTier(target: liveTarget, candidate: shorter), 2)
  }

  func testSingerSetEqualityIgnoresOrderAndPunctuation() {
    let target = song("千里之外", singer: "周杰伦/费玉清", interval: "04:00", source: "kw")
    let candidate = song("千里之外", singer: "费玉清、周杰伦.", interval: "04:04", source: "mg")
    XCTAssertEqual(ToggleSourceMatcher.matchTier(target: target, candidate: candidate), 0)
  }

  func testUnmatchedCandidatesKeepInputOrderAtEnd() {
    let target = song("千里之外", singer: "周杰伦", interval: "04:00", source: "kw")
    let exact = song("千里之外", singer: "周杰伦", interval: "04:00", source: "tx")
    let otherA = song("完全不同的歌", singer: "别人", interval: "03:00", source: "kw")
    let otherB = song("另一首歌", singer: "其他人", interval: "05:00", source: "kg")

    let sorted = ToggleSourceMatcher.sorted(
      target: target,
      candidates: [otherA, otherB, exact]
    )
    XCTAssertEqual(sorted.map(\.name), ["千里之外", "完全不同的歌", "另一首歌"])
  }
}
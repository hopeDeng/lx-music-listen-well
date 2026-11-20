import XCTest
@testable import LxMusic

final class DislikeRulesTests: XCTestCase {
  func testParseThreeTiers() {
    let r = DislikeRules(rules: "晴天@周杰伦\n七里香\n@林俊杰")
    XCTAssertTrue(r.names.contains("晴天@周杰伦"))
    XCTAssertTrue(r.musicNames.contains("七里香"))
    XCTAssertTrue(r.singerNames.contains("林俊杰"))
  }
  func testCanonicalDedupeKeepsOrder() {
    let r = DislikeRules(rules: "b\na\nb\n@a\n")
    XCTAssertEqual(r.canonical, "b\na\n@a")
  }
  func testEscapeAtAndLowerTrim() {
    let r = DislikeRules(rules: "A@B@C\n  D  ")
    XCTAssertTrue(r.names.contains("a@b#c"))
    XCTAssertTrue(r.musicNames.contains("d"))
  }
  func testHasDislikeTiers() {
    let r = DislikeRules(rules: "晴天@周杰伦\n七里香\n@林俊杰")
    XCTAssertTrue(r.hasDislike(name: "晴天", singer: "周杰伦"))
    XCTAssertTrue(r.hasDislike(name: "七里香", singer: " anyone "))
    XCTAssertTrue(r.hasDislike(name: "任意", singer: "林俊杰"))
    // 计划原文此处为 singer: "林俊杰" 断言 false，但 @林俊杰 规则按 Android
    // hasDislike（singerNames 命中）应为 true；改用未覆盖歌手保留负例意图。
    XCTAssertFalse(r.hasDislike(name: "晴天", singer: "其他歌手"))
  }
  func testHasDislikeEscapesSongSide() {
    let r = DislikeRules(rules: "a#b")
    XCTAssertTrue(r.hasDislike(name: "A@B", singer: ""))
  }
  func testAddAppendsCanonical() {
    let r = DislikeRules(rules: "x").adding(name: "Y", singer: "Z")
    XCTAssertEqual(r.canonical, "x\ny@z")
    XCTAssertTrue(r.hasDislike(name: "y", singer: "z"))
  }
  func testEmptyRules() {
    let r = DislikeRules(rules: "")
    XCTAssertEqual(r.canonical, "")
    XCTAssertFalse(r.hasDislike(name: "a", singer: "b"))
  }
  func testSkipSequential() {
    let disliked: Set<Int> = [1, 2]
    let next = DislikeSkip.nextIndex(mode: .listLoop, count: 4, current: 0, played: [], manual: true, randomPick: { $0.lowerBound }, isDisliked: { disliked.contains($0) })
    XCTAssertEqual(next, 3)
  }
  func testSkipAllDislikedNil() {
    let next = DislikeSkip.nextIndex(mode: .listLoop, count: 3, current: 0, played: [], manual: true, randomPick: { $0.lowerBound }, isDisliked: { _ in true })
    XCTAssertNil(next)
  }
  func testSkipRandomUsesPick() {
    let next = DislikeSkip.nextIndex(mode: .random, count: 4, current: 0, played: [], manual: false, randomPick: { $0.lowerBound }, isDisliked: { $0 == 1 || $0 == 2 })
    XCTAssertEqual(next, 3)
  }
  func testSingleLoopAutoReplaysWhenNotDisliked() {
    let next = DislikeSkip.nextIndex(mode: .singleLoop, count: 4, current: 2, played: [], manual: false, randomPick: { $0.lowerBound }, isDisliked: { _ in false })
    XCTAssertEqual(next, 2)
  }
  func testListAutoEndStops() {
    let next = DislikeSkip.nextIndex(mode: .list, count: 4, current: 3, played: [], manual: false, randomPick: { $0.lowerBound }, isDisliked: { _ in false })
    XCTAssertNil(next)
  }
  func testNoDislikeMatchesPolicy() {
    let next = DislikeSkip.nextIndex(mode: .listLoop, count: 4, current: 3, played: [], manual: false, randomPick: { $0.lowerBound }, isDisliked: { _ in false })
    XCTAssertEqual(next, 0)
  }
}
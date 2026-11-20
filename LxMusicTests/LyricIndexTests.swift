import XCTest
@testable import LxMusic

final class LyricIndexTests: XCTestCase {
  private let lines = [
    LyricLine(time: 0, text: "a"),
    LyricLine(time: 10, text: "b"),
    LyricLine(time: 20, text: "c"),
  ]

  func testMiddleLine() {
    XCTAssertEqual(LyricIndex.activeIndex(lines: lines, time: 15, offset: 0), 1)
  }

  func testOffsetShiftsActivation() {
    // 8s + 5s offset = 13s → 落在 [10, 20)
    XCTAssertEqual(LyricIndex.activeIndex(lines: lines, time: 8, offset: 5), 1)
    // 负 offset 回退激活行
    XCTAssertEqual(LyricIndex.activeIndex(lines: lines, time: 12, offset: -5), 0)
  }

  func testEmptyLinesReturnsNil() {
    XCTAssertNil(LyricIndex.activeIndex(lines: [], time: 10, offset: 0))
  }

  func testBeforeFirstLineReturnsNil() {
    let late = [LyricLine(time: 5, text: "a"), LyricLine(time: 10, text: "b")]
    XCTAssertNil(LyricIndex.activeIndex(lines: late, time: 2, offset: 0))
  }

  func testExactBoundaryActivatesThatLine() {
    XCTAssertEqual(LyricIndex.activeIndex(lines: lines, time: 10, offset: 0), 1)
    XCTAssertEqual(LyricIndex.activeIndex(lines: lines, time: 20, offset: 0), 2)
  }

  func testAfterLastLineStaysOnLast() {
    XCTAssertEqual(LyricIndex.activeIndex(lines: lines, time: 999, offset: 0), 2)
  }
}
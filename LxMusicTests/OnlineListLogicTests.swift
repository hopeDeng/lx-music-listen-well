import XCTest
@testable import LxMusic

final class OnlineListLogicTests: XCTestCase {
  private func q(_ keys: [String]) -> [String: JSONValue] {
    var obj: [String: JSONValue] = [:]
    for k in keys { obj[k] = .bool(true) }
    return ["_qualitys": .object(obj)]
  }
  func testBadge24bit() { XCTAssertEqual(LxQualityBadge.from(q(["flac24bit", "flac", "320k"])), .bit24) }
  func testBadgeSQ() { XCTAssertEqual(LxQualityBadge.from(q(["flac", "320k"])), .sq) }
  func testBadgeHQ() { XCTAssertEqual(LxQualityBadge.from(q(["320k", "128k"])), .hq) }
  func testBadgeNone() { XCTAssertEqual(LxQualityBadge.from(q(["128k"])), LxQualityBadge.none) }

  func testMultiSelectToggle() {
    var m = MultiSelectModel()
    m.tap(2); XCTAssertTrue(m.selected.contains(2))
    m.tap(2); XCTAssertFalse(m.selected.contains(2))
  }
  func testMultiSelectRange() {
    var m = MultiSelectModel()
    m.tap(2)              // 锚点 2
    m.rangeMode = true
    m.tap(5)              // 闭区间 2...5
    XCTAssertEqual(m.selected, Set([2, 3, 4, 5]))
  }
  func testSelectAllToggle() {
    var m = MultiSelectModel()
    m.toggleSelectAll(count: 3)
    XCTAssertEqual(m.selected, Set([0, 1, 2]))
    m.toggleSelectAll(count: 3)
    XCTAssertTrue(m.selected.isEmpty)
  }
}
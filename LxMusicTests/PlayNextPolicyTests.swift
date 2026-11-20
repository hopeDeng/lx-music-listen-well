import XCTest
@testable import LxMusic

final class PlayNextPolicyTests: XCTestCase {
  private func next(_ mode: PlayMode, count: Int, current: Int?, played: [Int] = [], manual: Bool = false) -> Int? {
    PlayNextPolicy.nextIndex(mode: mode, count: count, current: current, played: played, manual: manual, randomPick: { $0.lowerBound })
  }
  func testModeCycleOrder() {
    XCTAssertEqual(PlayMode.allCases.map(\.rawValue), ["listLoop", "random", "list", "singleLoop", "none"])
    XCTAssertEqual(PlayMode.listLoop.next, .random)
    XCTAssertEqual(PlayMode.none.next, .listLoop)
  }
  func testListLoopWraps() {
    XCTAssertEqual(next(.listLoop, count: 3, current: 2), 0)
  }
  func testListAutoStopsAtEnd() {
    XCTAssertNil(next(.list, count: 3, current: 2))
    XCTAssertEqual(next(.list, count: 3, current: 1), 2)
  }
  func testListManualWrapsAtEnd() {
    XCTAssertEqual(next(.list, count: 3, current: 2, manual: true), 0)
  }
  func testSingleLoopAutoReplays() {
    XCTAssertEqual(next(.singleLoop, count: 3, current: 1), 1)
  }
  func testSingleLoopManualAdvances() {
    XCTAssertEqual(next(.singleLoop, count: 3, current: 1, manual: true), 2)
  }
  func testNoneAutoStops() {
    XCTAssertNil(next(.none, count: 3, current: 1))
  }
  func testNoneManualWraps() {
    XCTAssertEqual(next(.none, count: 3, current: 2, manual: true), 0)
  }
  func testRandomExcludesPlayed() {
    // randomPick 取范围下界；played=[0,1] 时候选应剩 2
    XCTAssertEqual(next(.random, count: 3, current: 0, played: [0, 1]), 2)
  }
  func testRandomAllPlayedFallsBack() {
    XCTAssertEqual(next(.random, count: 2, current: 0, played: [0, 1]), 0)
  }
  func testRandomManualExcludesCurrent() {
    XCTAssertEqual(next(.random, count: 3, current: 1, manual: true), 0)
  }
  func testPrevUsesPlayedHistory() {
    XCTAssertEqual(PlayNextPolicy.prevIndex(mode: .random, count: 4, current: 2, played: [0, 3, 2], randomPick: { $0.lowerBound }), 3)
  }
  func testPrevListLoopWrapsToTail() {
    XCTAssertEqual(PlayNextPolicy.prevIndex(mode: .listLoop, count: 3, current: 0, played: [], randomPick: { $0.lowerBound }), 2)
  }
  func testPrevListAutoStopsAtHead() {
    XCTAssertNil(PlayNextPolicy.prevIndex(mode: .list, count: 3, current: 0, played: [], randomPick: { $0.lowerBound }))
  }
}
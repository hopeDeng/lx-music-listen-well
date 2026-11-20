import XCTest
@testable import LxMusic

final class ListOrganizeTests: XCTestCase {
  private func song(_ name: String, _ singer: String, _ interval: String?) -> MusicInfo {
    MusicInfo(id: name, name: name, singer: singer, source: "kw", interval: interval, albumName: nil, picUrl: nil, meta: [:])
  }
  func testSortByNameUp() {
    let s = [song("b","x","01:00"), song("a","y","02:00")]
    XCTAssertEqual(ListOrganize.sort(s, field: .name, direction: .up).map(\.name), ["a","b"])
  }
  func testSortByTimeUp() {
    let s = [song("b","x","02:00"), song("a","y","01:00")]
    XCTAssertEqual(ListOrganize.sort(s, field: .time, direction: .up).map(\.name), ["a","b"])
  }
  func testSortTimeNullFirst() {
    let s = [song("b","x","01:00"), song("a","y",nil)]
    XCTAssertEqual(ListOrganize.sort(s, field: .time, direction: .up).first?.name, "a")
  }
  func testDedupeGroups() {
    let s = [song("晴天","周杰伦","04:00"), song("晴天 (Live)","周杰伦","04:10"), song("稻香","周杰伦","03:00")]
    let groups = ListOrganize.duplicateGroups(s)
    XCTAssertEqual(groups.count, 1)
    XCTAssertEqual(groups.first?.count, 2)
  }
}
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

  // MARK: - 实际字段 `_types`（实证 kw musicSearch 返回，无 `_qualitys`）

  /// 构造 musicSdk 真实结构：`_types: {flac: {size: "16.3MB"}, ...}`，size 可为 null（榜单）。
  private func types(_ entries: [String: String?]) -> [String: JSONValue] {
    var obj: [String: JSONValue] = [:]
    for (k, size) in entries {
      obj[k] = .object(["size": size.map(JSONValue.string) ?? .null])
    }
    return ["_types": .object(obj)]
  }
  func testBadgeTypes24bit() {
    XCTAssertEqual(LxQualityBadge.from(types(["flac24bit": "30MB", "flac": "16MB", "320k": "5MB"])), .bit24)
  }
  func testBadgeTypesSQ() {
    // kw 搜索实测样例：{"flac":{"size":"16.3MB"},"320k":{"size":"5.93MB"},"128k":{"size":"2.37MB"}}
    XCTAssertEqual(LxQualityBadge.from(types(["flac": "16.3MB", "320k": "5.93MB", "128k": "2.37MB"])), .sq)
  }
  func testBadgeTypesHQ() {
    XCTAssertEqual(LxQualityBadge.from(types(["320k": "5.93MB", "128k": "2.37MB"])), .hq)
  }
  func testBadgeTypesNone() {
    XCTAssertEqual(LxQualityBadge.from(types(["128k": "2.37MB"])), LxQualityBadge.none)
  }
  func testBadgeTypesNullSizeStillCounts() {
    // 榜单 _types 的 size 为 null，但键存在即代表有该音质
    XCTAssertEqual(LxQualityBadge.from(types(["flac": nil])), .sq)
  }
  func testBadgeTypesApe() {
    XCTAssertEqual(LxQualityBadge.from(types(["ape": "20MB", "320k": "5MB"])), .sq)
  }
  func testBadgeQualitysTakesPrecedenceOverTypes() {
    var raw = types(["128k": "2MB"])
    raw["_qualitys"] = .object(["flac24bit": .bool(true)])
    XCTAssertEqual(LxQualityBadge.from(raw), .bit24)
  }
  func testBadgeEmptyRaw() {
    XCTAssertEqual(LxQualityBadge.from([:]), LxQualityBadge.none)
  }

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
  func testMultiSelectIDIndexMapping() {
    let ids = ["a", "b", "c"]
    XCTAssertEqual(multiSelectIndices(of: ["c", "missing", "a"], in: ids), [0, 2])
    XCTAssertEqual(multiSelectValues(at: [0, 3, 2], in: ids), ["a", "c"])
  }

  func testOnlineSongSelectionKeysDisambiguateDuplicates() {
    let songs = [
      OnlineSong(musicInfo: MusicInfo(id: "same", name: "A", singer: "X", source: "kw")),
      OnlineSong(musicInfo: MusicInfo(id: "other", name: "B", singer: "Y", source: "kw")),
      OnlineSong(musicInfo: MusicInfo(id: "same", name: "C", singer: "Z", source: "kw")),
    ]

    let keys = onlineSongSelectionKeys(songs)

    XCTAssertEqual(keys.count, 3)
    XCTAssertEqual(Set(keys).count, 3)
    XCTAssertEqual(keys[0], OnlineSongSelectionKey(source: "kw", id: "same", occurrence: 0))
    XCTAssertEqual(keys[1], OnlineSongSelectionKey(source: "kw", id: "other", occurrence: 0))
    XCTAssertEqual(keys[2], OnlineSongSelectionKey(source: "kw", id: "same", occurrence: 1))
  }

  func testAddToPlaylistCommitFiltersInvalidTargetsAndWritesBeforeQueueRemoval() {
    let infos = [MusicInfo(id: "1", name: "歌曲1", singer: "歌手", source: "kw")]
    var events: [String] = []
    let submitted = AddToPlaylistCommit.execute(
      infos: infos,
      selectedIDs: ["a", "missing"],
      validTargetIDs: ["a", "b"],
      isMove: true,
      sourceListID: UserLibraryStore.tempID,
      tempID: UserLibraryStore.tempID,
      locationType: "top",
      add: { _, ids, location in events.append("add:\(ids.joined(separator: ",")):\(location ?? "-")") },
      move: { _, _, _, _ in events.append("move") },
      removeFromQueue: { _ in events.append("remove") }
    )

    XCTAssertTrue(submitted)
    XCTAssertEqual(events, ["add:a:top", "remove"])
  }

  func testAddToPlaylistCommitSkipsWhenNoValidTargets() {
    let infos = [MusicInfo(id: "1", name: "歌曲1", singer: "歌手", source: "kw")]
    var events: [String] = []
    let submitted = AddToPlaylistCommit.execute(
      infos: infos,
      selectedIDs: ["missing"],
      validTargetIDs: ["a", "b"],
      isMove: false,
      sourceListID: nil,
      tempID: UserLibraryStore.tempID,
      locationType: nil,
      add: { _, _, _ in events.append("add") },
      move: { _, _, _, _ in events.append("move") },
      removeFromQueue: { _ in events.append("remove") }
    )

    XCTAssertFalse(submitted)
    XCTAssertTrue(events.isEmpty)
  }

  func testAddToPlaylistCommitAppendsToPlayQueueTarget() {
    let infos = [MusicInfo(id: "1", name: "歌曲1", singer: "歌手", source: "kw")]
    var events: [String] = []
    let submitted = AddToPlaylistCommit.execute(
      infos: infos,
      selectedIDs: [UserLibraryStore.tempID],
      validTargetIDs: [UserLibraryStore.tempID, "a"],
      isMove: false,
      sourceListID: nil,
      tempID: UserLibraryStore.tempID,
      locationType: nil,
      add: { songs, ids, location in events.append("add:\(ids.joined(separator: ",")):\(location ?? "-")") },
      move: { _, _, _, _ in events.append("move") },
      removeFromQueue: { _ in events.append("remove") },
      appendToQueue: { songs in events.append("queue:\(songs.count)") }
    )

    XCTAssertTrue(submitted)
    XCTAssertEqual(events, ["add:temp:-", "queue:1"])
  }
}

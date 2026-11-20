import XCTest
@testable import LxMusic

/// .lxmc 导入/导出 round-trip（S4-T5）：
/// Store 造数据 → encodeAll → decode → 导入新 Store → 歌单/歌曲一致；
/// love id 映射 loved → love → loved 往返；.part 同 id 冲突覆盖/副本。
@MainActor
final class LxmcImporterTests: XCTestCase {
  private var directories: [URL] = []

  override func tearDownWithError() throws {
    for directory in directories {
      try? FileManager.default.removeItem(at: directory)
    }
    directories = []
  }

  private func makeStore() -> UserLibraryStore {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    directories.append(directory)
    return UserLibraryStore(directory: directory)
  }

  private func song(_ id: String, source: String = "kw") -> MusicInfo {
    MusicInfo(id: id, name: "歌曲\(id)", singer: "歌手\(id)", source: source)
  }

  private func exportAll(_ store: UserLibraryStore) throws -> Data {
    let lists = [store.defaultList, store.loveList] + store.userPlaylists
    return try LxmcCodec.encodeAll(lists.map {
      LxmcImporter.lxmcList(from: $0, defaultName: "试听列表", loveName: "我的收藏")
    })
  }

  private func assertPlaylist(
    _ actual: UserPlaylist?,
    matches expected: UserPlaylist,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    guard let actual else {
      XCTFail("缺少歌单 \(expected.id)", file: file, line: line)
      return
    }
    XCTAssertEqual(actual.id, expected.id, file: file, line: line)
    XCTAssertEqual(actual.name, expected.name, file: file, line: line)
    XCTAssertEqual(actual.songs, expected.songs, file: file, line: line)
    XCTAssertEqual(actual.isLoved, expected.isLoved, file: file, line: line)
    XCTAssertEqual(actual.source, expected.source, file: file, line: line)
    XCTAssertEqual(actual.sourceListId, expected.sourceListId, file: file, line: line)
  }

  // MARK: - 全量 round-trip

  func testAllRoundTripPreservesPlaylistsAndSongs() throws {
    let source = makeStore()
    source.add(song("d1"), to: UserLibraryStore.defaultID)
    source.add(song("d2", source: "tx"), to: UserLibraryStore.defaultID)
    source.toggleLove(song("l1"))
    source.toggleLove(song("l2", source: "wy"))
    let run = source.createPlaylist(name: "夜跑", source: "kw", sourceListId: "board-1")
    source.add(song("r1"), to: run.id)
    source.add(song("r2"), to: run.id)
    let plain = source.createPlaylist(name: "随手听")
    source.add(song("p1"), to: plain.id)

    let data = try exportAll(source)
    let target = makeStore()
    let outcome = try LxmcImporter.importData(data, into: target)
    XCTAssertEqual(outcome, .imported)

    XCTAssertEqual(target.playlists.count, source.playlists.count)
    assertPlaylist(target.playlist(id: UserLibraryStore.defaultID), matches: source.defaultList)
    assertPlaylist(target.playlist(id: UserLibraryStore.loveID), matches: source.loveList)
    assertPlaylist(target.playlist(id: run.id), matches: source.playlist(id: run.id)!)
    assertPlaylist(target.playlist(id: plain.id), matches: source.playlist(id: plain.id)!)
    XCTAssertEqual(target.userPlaylists.map(\.id), source.userPlaylists.map(\.id))
  }

  func testLoveIDMapsLovedToLoveAndBack() throws {
    XCTAssertEqual(LxmcImporter.mappedListID("love"), UserLibraryStore.loveID)
    XCTAssertEqual(LxmcImporter.exportListID(UserLibraryStore.loveID), "love")

    let source = makeStore()
    source.toggleLove(song("l1"))
    source.toggleLove(song("l2", source: "tx"))

    // loved → love（导出）
    let exported = LxmcImporter.lxmcList(
      from: source.loveList, defaultName: "试听列表", loveName: "我的收藏"
    )
    XCTAssertEqual(exported.id, "love")

    // love → loved（导入新 Store；love 列表恒存在，.part 走冲突覆盖分支）
    let data = try LxmcCodec.encodePart(exported)
    let target = makeStore()
    guard case .conflict(let conflict) = try LxmcImporter.importData(data, into: target) else {
      return XCTFail("love 列表已存在应返回冲突")
    }
    LxmcImporter.overwrite(conflict, in: target)
    XCTAssertEqual(target.lovedSongs, source.lovedSongs)
    XCTAssertTrue(target.loveList.isLoved)

    // 再次导出仍为 love
    let reExported = LxmcImporter.lxmcList(
      from: target.loveList, defaultName: "试听列表", loveName: "我的收藏"
    )
    XCTAssertEqual(reExported.id, "love")
    XCTAssertEqual(reExported.list, source.lovedSongs)
  }

  func testAllImportMapsLoveList() throws {
    let lists = [
      LxmcList(id: "default", name: "试听列表", list: [song("d1")]),
      LxmcList(id: "love", name: "我的收藏", list: [song("l1"), song("l2")]),
    ]
    let target = makeStore()
    let data = try LxmcCodec.encodeAll(lists)
    XCTAssertEqual(try LxmcImporter.importData(data, into: target), .imported)
    XCTAssertEqual(target.defaultList.songs.map(\.id), ["d1"])
    XCTAssertEqual(target.lovedSongs.map(\.id), ["l1", "l2"])
    XCTAssertTrue(target.loveList.isLoved)
  }

  // MARK: - .part 导入

  func testPartImportCreatesNewList() throws {
    let list = LxmcList(id: "p1", name: "导入歌单", source: "tx", sourceListId: "s1", list: [song("a"), song("b")])
    let target = makeStore()
    let data = try LxmcCodec.encodePart(list)
    XCTAssertEqual(try LxmcImporter.importData(data, into: target), .imported)
    let imported = target.playlist(id: "p1")
    XCTAssertEqual(imported?.name, "导入歌单")
    XCTAssertEqual(imported?.songs.map(\.id), ["a", "b"])
    XCTAssertEqual(imported?.source, "tx")
    XCTAssertEqual(imported?.sourceListId, "s1")
  }

  func testPartImportSameIDReturnsConflict() throws {
    let target = makeStore()
    let existing = target.createPlaylist(name: "旧名")
    target.add(song("old"), to: existing.id)
    let list = LxmcList(id: existing.id, name: "新名", list: [song("new")])
    let data = try LxmcCodec.encodePart(list)
    XCTAssertEqual(try LxmcImporter.importData(data, into: target), .conflict(list))
    // 冲突未决策前原列表不变
    XCTAssertEqual(target.playlist(id: existing.id)?.songs.map(\.id), ["old"])
    XCTAssertEqual(target.playlist(id: existing.id)?.name, "旧名")
  }

  func testPartConflictOverwriteReplacesSongsAndRenames() throws {
    let target = makeStore()
    let existing = target.createPlaylist(name: "旧名")
    target.add(song("old"), to: existing.id)
    let list = LxmcList(id: existing.id, name: "新名", list: [song("n1"), song("n2")])
    let data = try LxmcCodec.encodePart(list)
    guard case .conflict(let conflict) = try LxmcImporter.importData(data, into: target) else {
      return XCTFail("应返回冲突")
    }
    LxmcImporter.overwrite(conflict, in: target)
    XCTAssertEqual(target.playlist(id: existing.id)?.songs.map(\.id), ["n1", "n2"])
    XCTAssertEqual(target.playlist(id: existing.id)?.name, "新名")
  }

  func testPartConflictCopyCreatesTimestampedDuplicate() throws {
    let target = makeStore()
    let existing = target.createPlaylist(name: "旧名")
    target.add(song("old"), to: existing.id)
    let list = LxmcList(id: existing.id, name: "副本名", list: [song("n1")])
    let data = try LxmcCodec.encodePart(list)
    guard case .conflict(let conflict) = try LxmcImporter.importData(data, into: target) else {
      return XCTFail("应返回冲突")
    }
    LxmcImporter.copy(conflict, into: target, timestamp: 1_700_000_000)
    XCTAssertEqual(target.playlist(id: existing.id)?.songs.map(\.id), ["old"])
    let copy = target.playlist(id: existing.id + "__1700000000")
    XCTAssertEqual(copy?.name, "副本名")
    XCTAssertEqual(copy?.songs.map(\.id), ["n1"])
  }

  func testPartLoveConflictOverwriteKeepsLocalName() throws {
    let target = makeStore()
    target.toggleLove(song("old"))
    let list = LxmcList(id: "love", name: "安卓收藏名", list: [song("n1")])
    let data = try LxmcCodec.encodePart(list)
    guard case .conflict(let conflict) = try LxmcImporter.importData(data, into: target) else {
      return XCTFail("love 已存在应返回冲突")
    }
    LxmcImporter.overwrite(conflict, in: target)
    XCTAssertEqual(target.lovedSongs.map(\.id), ["n1"])
    XCTAssertEqual(target.loveList.name, "我的收藏")
  }

  func testPartDefaultConflictOverwriteKeepsLocalName() throws {
    let target = makeStore()
    target.add(song("old"), to: UserLibraryStore.defaultID)
    let list = LxmcList(id: "default", name: "安卓试听名", list: [song("n1")])
    let data = try LxmcCodec.encodePart(list)
    guard case .conflict(let conflict) = try LxmcImporter.importData(data, into: target) else {
      return XCTFail("default 已存在应返回冲突")
    }
    LxmcImporter.overwrite(conflict, in: target)
    XCTAssertEqual(target.defaultList.songs.map(\.id), ["n1"])
    XCTAssertEqual(target.defaultList.name, "试听列表")
  }

  // MARK: - 错误路径

  func testImportInvalidDataThrows() {
    let target = makeStore()
    XCTAssertThrowsError(try LxmcImporter.importData(Data("not lxmc".utf8), into: target))
    XCTAssertTrue(target.userPlaylists.isEmpty)
  }
}
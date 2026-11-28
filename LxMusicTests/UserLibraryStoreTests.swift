import XCTest
@testable import LxMusic

@MainActor
final class UserLibraryStoreTests: XCTestCase {
  private var directory: URL!

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: directory)
  }

  private func song(_ id: String, source: String = "kw") -> MusicInfo {
    MusicInfo(id: id, name: "歌曲\(id)", singer: "歌手", source: source)
  }

  func testStartsWithLoveList() {
    let store = UserLibraryStore(directory: directory)
    XCTAssertEqual(store.loveList.id, UserLibraryStore.loveID)
    XCTAssertTrue(store.loveList.songs.isEmpty)
    XCTAssertTrue(store.userPlaylists.isEmpty)
  }

  func testToggleLoveAddsAndRemoves() {
    let store = UserLibraryStore(directory: directory)
    let track = song("1")
    XCTAssertFalse(store.isLoved(track))
    XCTAssertTrue(store.toggleLove(track))
    XCTAssertTrue(store.isLoved(track))
    XCTAssertEqual(store.lovedSongs.count, 1)
    XCTAssertFalse(store.toggleLove(track))
    XCTAssertFalse(store.isLoved(track))
  }

  func testAddToPlaylistDeduplicates() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "  夜跑  ")
    XCTAssertEqual(playlist.name, "夜跑")
    store.add(song("1"), to: playlist.id)
    store.add(song("1"), to: playlist.id)
    store.add(song("1", source: "tx"), to: playlist.id)
    XCTAssertEqual(store.playlist(id: playlist.id)?.songs.count, 2)
    XCTAssertTrue(store.contains(song("1"), in: playlist.id))
  }

  func testDifferentSourcesAreDistinct() {
    let store = UserLibraryStore(directory: directory)
    store.toggleLove(song("1", source: "kw"))
    store.toggleLove(song("1", source: "tx"))
    XCTAssertEqual(store.lovedSongs.count, 2)
  }

  func testCreatePlaylistRecordsSourceListId() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "夜航歌单", source: "tx", sourceListId: "l1")
    XCTAssertEqual(playlist.source, "tx")
    XCTAssertEqual(playlist.sourceListId, "l1")
    XCTAssertNil(store.createPlaylist(name: "普通").source)
    XCTAssertNil(store.createPlaylist(name: "普通").sourceListId)
  }

  func testReplaceSongsOverwritesPlaylist() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "收藏", source: "kw", sourceListId: "l1")
    store.add(song("1"), to: playlist.id)
    store.replaceSongs(in: playlist.id, with: [song("2"), song("3")])
    XCTAssertEqual(store.playlist(id: playlist.id)?.songs.map(\.id), ["2", "3"])
    XCTAssertEqual(store.playlist(id: playlist.id)?.sourceListId, "l1")
  }

  func testUserPlaylistDecodesLegacyJSONWithoutSourceFields() throws {
    let legacy = """
    {"id":"p1","name":"旧歌单","songs":[],"createdAt":0,"isLoved":false}
    """
    let playlist = try JSONDecoder().decode(UserPlaylist.self, from: Data(legacy.utf8))
    XCTAssertEqual(playlist.id, "p1")
    XCTAssertNil(playlist.source)
    XCTAssertNil(playlist.sourceListId)
  }

  func testRenameAndDelete() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "旧名")
    store.rename(playlist.id, to: "新名")
    XCTAssertEqual(store.playlist(id: playlist.id)?.name, "新名")
    store.delete(playlist.id)
    XCTAssertNil(store.playlist(id: playlist.id))
    XCTAssertNotNil(store.playlist(id: UserLibraryStore.loveID))
  }

  func testRecentDeduplicatesAndCaps() {
    let store = UserLibraryStore(directory: directory, recentLimit: 3)
    store.recordRecent(song("1"))
    store.recordRecent(song("2"))
    store.recordRecent(song("1"))
    XCTAssertEqual(store.recent.map(\.id), ["1", "2"])
    store.recordRecent(song("3"))
    store.recordRecent(song("4"))
    XCTAssertEqual(store.recent.map(\.id), ["4", "3", "1"])
  }

  func testPersistsAcrossInstances() {
    let first = UserLibraryStore(directory: directory)
    first.toggleLove(song("1"))
    first.recordRecent(song("2"))
    let playlist = first.createPlaylist(name: "收藏夹")
    first.add(song("3"), to: playlist.id)

    let second = UserLibraryStore(directory: directory)
    XCTAssertTrue(second.isLoved(song("1")))
    XCTAssertEqual(second.recent.map(\.id), ["2"])
    XCTAssertEqual(second.userPlaylists.count, 1)
    XCTAssertEqual(second.userPlaylists.first?.songs.map(\.id), ["3"])
  }

  func testClearRecent() {
    let store = UserLibraryStore(directory: directory)
    store.recordRecent(song("1"))
    store.clearRecent()
    XCTAssertTrue(store.recent.isEmpty)
  }

  func testSnapshotRoundTrip() {
    let store = UserLibraryStore(directory: directory)
    store.toggleLove(song("1"))
    store.recordRecent(song("2"))
    let playlist = store.createPlaylist(name: "通勤")

    let restored = UserLibraryStore(directory: directory)
    restored.replace(with: store.snapshot)

    XCTAssertTrue(restored.isLoved(song("1")))
    XCTAssertEqual(restored.recent.map(\.id), ["2"])
    XCTAssertEqual(restored.playlist(id: playlist.id)?.name, "通勤")
  }

  func testMergeAddsRemotePlaylistsAndSongs() {
    let store = UserLibraryStore(directory: directory)
    store.toggleLove(song("1"))
    store.recordRecent(song("1"))

    let remote = UserLibrarySnapshot(
      playlists: [
        UserPlaylist(id: UserLibraryStore.loveID, name: "我的收藏", songs: [song("1"), song("2")], isLoved: true),
        UserPlaylist(id: "remote-1", name: "远端歌单", songs: [song("3")]),
      ],
      recent: [song("1"), song("2")]
    )

    let added = store.merge(remote)

    XCTAssertEqual(added.playlists, 1)
    XCTAssertEqual(added.songs, 2)
    XCTAssertEqual(store.lovedSongs.map(\.id), ["1", "2"])
    XCTAssertEqual(store.playlist(id: "remote-1")?.songs.map(\.id), ["3"])
    XCTAssertEqual(store.recent.map(\.id), ["1", "2"])
    XCTAssertEqual(store.userPlaylists.count, 1)
  }

  func testMergeUnionsExistingPlaylistSongs() {
    let store = UserLibraryStore(directory: directory)
    let local = store.createPlaylist(name: "本地歌单")
    store.add(song("a"), to: local.id)

    let remote = UserLibrarySnapshot(
      playlists: [
        UserPlaylist(id: local.id, name: "远端重命名", songs: [song("a"), song("b")])
      ]
    )
    let added = store.merge(remote)

    XCTAssertEqual(added.playlists, 0)
    XCTAssertEqual(added.songs, 1)
    XCTAssertEqual(store.playlist(id: local.id)?.name, "本地歌单")
    XCTAssertEqual(store.playlist(id: local.id)?.songs.map(\.id), ["a", "b"])
  }

  func testReplaceOverwritesLocalData() {
    let store = UserLibraryStore(directory: directory)
    store.toggleLove(song("local"))
    store.recordRecent(song("local"))

    store.replace(with: UserLibrarySnapshot(
      playlists: [UserPlaylist(id: "remote", name: "远端", songs: [song("remote")])],
      recent: [song("remote")]
    ))

    XCTAssertFalse(store.isLoved(song("local")))
    XCTAssertEqual(store.recent.map(\.id), ["remote"])
    XCTAssertEqual(store.userPlaylists.map(\.id), ["remote"])
    XCTAssertTrue(store.playlists.contains(where: { $0.isLoved }))
  }

  // MARK: - S4-T3 default 试听列表 / 排序 / 去重 / 移动 / 位置 / 列表排序

  private func namedSong(_ id: String, name: String, source: String = "kw") -> MusicInfo {
    MusicInfo(id: id, name: name, singer: "歌手", source: source)
  }

  func testStartsWithDefaultList() {
    let store = UserLibraryStore(directory: directory)
    let list = store.playlist(id: UserLibraryStore.defaultID)
    XCTAssertEqual(list?.id, "default")
    XCTAssertEqual(list?.name, "试听列表")
    XCTAssertEqual(list?.songs.count, 0)
    XCTAssertEqual(store.defaultList.id, UserLibraryStore.defaultID)
    // default 不属于用户自建歌单
    XCTAssertTrue(store.userPlaylists.isEmpty)
    XCTAssertEqual(store.loveList.id, UserLibraryStore.loveID)
  }

  func testDefaultListCannotRenameOrDelete() {
    let store = UserLibraryStore(directory: directory)
    store.rename(UserLibraryStore.defaultID, to: "改名")
    XCTAssertEqual(store.playlist(id: UserLibraryStore.defaultID)?.name, "试听列表")
    store.delete(UserLibraryStore.defaultID)
    XCTAssertNotNil(store.playlist(id: UserLibraryStore.defaultID))
  }

  func testDefaultListPersistsAcrossInstances() {
    let first = UserLibraryStore(directory: directory)
    first.add(song("1"), to: UserLibraryStore.defaultID)
    let second = UserLibraryStore(directory: directory)
    XCTAssertEqual(second.playlist(id: UserLibraryStore.defaultID)?.songs.map(\.id), ["1"])
  }

  func testSortListSortsAndPersists() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "排序")
    store.add(namedSong("1", name: "b"), to: playlist.id)
    store.add(namedSong("2", name: "a"), to: playlist.id)
    store.add(namedSong("3", name: "c"), to: playlist.id)

    store.sortList(id: playlist.id, field: .name, direction: .up)
    XCTAssertEqual(store.playlist(id: playlist.id)?.songs.map(\.name), ["a", "b", "c"])

    let reloaded = UserLibraryStore(directory: directory)
    XCTAssertEqual(reloaded.playlist(id: playlist.id)?.songs.map(\.name), ["a", "b", "c"])

    store.sortList(id: playlist.id, field: .name, direction: .down)
    XCTAssertEqual(store.playlist(id: playlist.id)?.songs.map(\.name), ["c", "b", "a"])
  }

  func testSortListRandomKeepsAllSongs() {
    let store = UserLibraryStore(directory: directory)
    store.add(song("1"), to: UserLibraryStore.defaultID)
    store.add(song("2"), to: UserLibraryStore.defaultID)
    store.add(song("3"), to: UserLibraryStore.defaultID)
    store.sortList(id: UserLibraryStore.defaultID, field: .name, direction: .random)
    XCTAssertEqual(
      Set(store.playlist(id: UserLibraryStore.defaultID)?.songs.map(\.id) ?? []),
      ["1", "2", "3"]
    )
  }

  func testDedupeKeepsFirstSongPerGroup() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "去重")
    store.add(namedSong("d1", name: "晴天"), to: playlist.id)
    store.add(namedSong("d2", name: "晴天 (Live)"), to: playlist.id)
    store.add(namedSong("d3", name: "稻香"), to: playlist.id)

    let removed = store.dedupe(id: playlist.id, keepFirst: true)
    XCTAssertEqual(removed, 1)
    XCTAssertEqual(store.playlist(id: playlist.id)?.songs.map(\.id), ["d1", "d3"])

    let reloaded = UserLibraryStore(directory: directory)
    XCTAssertEqual(reloaded.playlist(id: playlist.id)?.songs.map(\.id), ["d1", "d3"])
  }

  func testDedupeKeepLastSongPerGroup() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "去重")
    store.add(namedSong("d1", name: "晴天"), to: playlist.id)
    store.add(namedSong("d2", name: "晴天 (Live)"), to: playlist.id)
    store.add(namedSong("d3", name: "稻香"), to: playlist.id)

    let removed = store.dedupe(id: playlist.id, keepFirst: false)
    XCTAssertEqual(removed, 1)
    XCTAssertEqual(store.playlist(id: playlist.id)?.songs.map(\.id), ["d2", "d3"])
  }

  func testDedupeWithoutDuplicatesReturnsZero() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "无重复")
    store.add(namedSong("d1", name: "晴天"), to: playlist.id)
    store.add(namedSong("d2", name: "稻香"), to: playlist.id)
    XCTAssertEqual(store.dedupe(id: playlist.id), 0)
    XCTAssertEqual(store.playlist(id: playlist.id)?.songs.count, 2)
  }

  func testMoveSongInsertsAtTopByDefault() {
    let store = UserLibraryStore(directory: directory)
    let source = store.createPlaylist(name: "源")
    let target = store.createPlaylist(name: "目标")
    store.add(song("1"), to: source.id)
    store.add(song("2"), to: source.id)
    store.add(song("3"), to: target.id)

    store.move(song("2"), from: source.id, to: target.id)
    XCTAssertEqual(store.playlist(id: source.id)?.songs.map(\.id), ["1"])
    XCTAssertEqual(store.playlist(id: target.id)?.songs.map(\.id), ["2", "3"])
  }

  func testMoveSongInsertsAtBottom() {
    let store = UserLibraryStore(directory: directory)
    let source = store.createPlaylist(name: "源")
    let target = store.createPlaylist(name: "目标")
    store.add(song("1"), to: source.id)
    store.add(song("2"), to: source.id)
    store.add(song("3"), to: target.id)

    store.move(song("2"), from: source.id, to: target.id, locationType: "bottom")
    XCTAssertEqual(store.playlist(id: source.id)?.songs.map(\.id), ["1"])
    XCTAssertEqual(store.playlist(id: target.id)?.songs.map(\.id), ["3", "2"])
  }

  func testMoveSongExistingInTargetOnlyRemovesFromSource() {
    let store = UserLibraryStore(directory: directory)
    let source = store.createPlaylist(name: "源")
    let target = store.createPlaylist(name: "目标")
    store.add(song("1"), to: source.id)
    store.add(song("2"), to: source.id)
    store.add(song("2"), to: target.id)

    store.move(song("2"), from: source.id, to: target.id)
    XCTAssertEqual(store.playlist(id: source.id)?.songs.map(\.id), ["1"])
    XCTAssertEqual(store.playlist(id: target.id)?.songs.map(\.id), ["2"])
  }

  /// updatePosition 使用 0 基下标
  func testUpdatePositionUsesZeroBasedIndex() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "位置")
    store.add(song("1"), to: playlist.id)
    store.add(song("2"), to: playlist.id)
    store.add(song("3"), to: playlist.id)

    store.updatePosition(id: playlist.id, song: song("3"), toIndex: 0)
    XCTAssertEqual(store.playlist(id: playlist.id)?.songs.map(\.id), ["3", "1", "2"])
  }

  func testUpdatePositionClampsOutOfRange() {
    let store = UserLibraryStore(directory: directory)
    let playlist = store.createPlaylist(name: "位置")
    store.add(song("1"), to: playlist.id)
    store.add(song("2"), to: playlist.id)
    store.add(song("3"), to: playlist.id)

    store.updatePosition(id: playlist.id, song: song("1"), toIndex: 99)
    XCTAssertEqual(store.playlist(id: playlist.id)?.songs.map(\.id), ["2", "3", "1"])
  }

  /// reorderLists 采用 SwiftUI move(fromOffsets:toOffset:) 约定：to 为移除前的目标下标
  func testReorderListsMovesUserPlaylists() {
    let store = UserLibraryStore(directory: directory)
    let a = store.createPlaylist(name: "A")
    let b = store.createPlaylist(name: "B")
    let c = store.createPlaylist(name: "C")
    XCTAssertEqual(store.userPlaylists.map(\.id), [a.id, b.id, c.id])

    store.reorderLists(from: 0, to: 3)
    XCTAssertEqual(store.userPlaylists.map(\.id), [b.id, c.id, a.id])

    store.reorderLists(from: 2, to: 0)
    XCTAssertEqual(store.userPlaylists.map(\.id), [a.id, b.id, c.id])
  }

  func testReorderListsPersists() {
    let store = UserLibraryStore(directory: directory)
    let a = store.createPlaylist(name: "A")
    let b = store.createPlaylist(name: "B")
    store.reorderLists(from: 0, to: 2)

    let reloaded = UserLibraryStore(directory: directory)
    XCTAssertEqual(reloaded.userPlaylists.map(\.id), [b.id, a.id])
  }

  func testMergeUnionsDefaultList() {
    let store = UserLibraryStore(directory: directory)
    store.add(song("local"), to: UserLibraryStore.defaultID)

    let remote = UserLibrarySnapshot(
      playlists: [
        UserPlaylist(id: UserLibraryStore.defaultID, name: "试听列表", songs: [song("local"), song("remote")])
      ]
    )
    let added = store.merge(remote)
    XCTAssertEqual(added.playlists, 0)
    XCTAssertEqual(added.songs, 1)
    XCTAssertEqual(store.defaultList.songs.map(\.id), ["local", "remote"])
  }

  func testReplaceEnsuresDefaultList() {
    let store = UserLibraryStore(directory: directory)
    store.replace(with: UserLibrarySnapshot(
      playlists: [UserPlaylist(id: "remote", name: "远端", songs: [])]
    ))
    XCTAssertNotNil(store.playlist(id: UserLibraryStore.defaultID))
    XCTAssertTrue(store.playlists.contains(where: { $0.isLoved }))
  }

  func testBulkAddToSelectedTargets() {
    let store = UserLibraryStore(directory: directory)
    let first = store.createPlaylist(name: "第一")
    let second = store.createPlaylist(name: "第二")
    let targets = [UserLibraryStore.loveID, first.id, second.id]

    store.add([song("1")], to: targets)
    store.add([song("1")], to: targets)

    XCTAssertTrue(store.contains(song("1"), in: UserLibraryStore.loveID))
    XCTAssertTrue(store.contains(song("1"), in: first.id))
    XCTAssertTrue(store.contains(song("1"), in: second.id))
    XCTAssertEqual(store.playlist(id: first.id)?.songs.count, 1)
    XCTAssertEqual(store.playlist(id: second.id)?.songs.count, 1)
  }

  func testBulkMoveSongToMultipleTargets() {
    let store = UserLibraryStore(directory: directory)
    let source = store.createPlaylist(name: "源")
    let first = store.createPlaylist(name: "第一")
    let second = store.createPlaylist(name: "第二")
    store.add([song("1"), song("2")], to: [source.id])

    store.move([song("2")], from: source.id, to: [first.id, second.id])

    XCTAssertEqual(store.playlist(id: source.id)?.songs.map(\.id), ["1"])
    XCTAssertTrue(store.contains(song("2"), in: first.id))
    XCTAssertTrue(store.contains(song("2"), in: second.id))
  }

  func testBulkMoveDoesNotRemoveSourceWhenNoValidTarget() {
    let store = UserLibraryStore(directory: directory)
    let source = store.createPlaylist(name: "源")
    store.add([song("1")], to: [source.id])

    store.move([song("1")], from: source.id, to: ["missing"])

    XCTAssertEqual(store.playlist(id: source.id)?.songs.map(\.id), ["1"])
  }

  func testBulkAddHonorsTopLocation() {
    let store = UserLibraryStore(directory: directory)
    let target = store.createPlaylist(name: "目标")
    store.add([song("1"), song("2")], to: [target.id])

    store.add([song("3")], to: [target.id], locationType: "top")

    XCTAssertEqual(store.playlist(id: target.id)?.songs.map(\.id), ["3", "1", "2"])
  }
}

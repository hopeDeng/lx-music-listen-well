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
}

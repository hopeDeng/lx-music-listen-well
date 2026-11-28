import Foundation

@MainActor
final class UserLibraryStore: ObservableObject {
  static let loveID = "loved"
  /// 试听列表（对照 Android LIST_IDS.DEFAULT；导出 .lxmc 时 id 保持 "default"）
  static let defaultID = "default"
  /// 当前播放队列（对照 Android LIST_IDS.TEMP；仅 UI 展示，不持久化）
  static let tempID = "temp"

  @Published private(set) var playlists: [UserPlaylist] = []
  @Published private(set) var recent: [MusicInfo] = []

  private let fileManager = FileManager.default
  private let directory: URL
  private let recentLimit: Int

  init(directory: URL? = nil, recentLimit: Int = 100) {
    let base = directory ?? fileManager
      .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("LxMusic/Library", isDirectory: true)
    self.directory = base
    self.recentLimit = recentLimit
    try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
    load()
  }

  var loveList: UserPlaylist {
    playlists.first(where: { $0.isLoved }) ?? UserPlaylist(
      id: Self.loveID,
      name: "我的收藏",
      isLoved: true
    )
  }

  var lovedSongs: [MusicInfo] { loveList.songs }

  var defaultList: UserPlaylist {
    playlist(id: Self.defaultID) ?? UserPlaylist(id: Self.defaultID, name: "试听列表")
  }

  /// 用户自建歌单（不含 default/love），保持数组顺序（对照 Android allList 顺序，支持 reorderLists）
  var userPlaylists: [UserPlaylist] {
    playlists.filter { isUserPlaylist($0) }
  }

  func playlist(id: String) -> UserPlaylist? {
    playlists.first(where: { $0.id == id })
  }

  func isLoved(_ song: MusicInfo) -> Bool {
    loveList.songs.contains { key($0) == key(song) }
  }

  @discardableResult
  func toggleLove(_ song: MusicInfo) -> Bool {
    if let index = loveListIndex, let songIndex = playlist(at: index).songs.firstIndex(where: { key($0) == key(song) }) {
      playlists[index].songs.remove(at: songIndex)
      save()
      return false
    }
    add(song, to: Self.loveID)
    return true
  }

  @discardableResult
  func createPlaylist(
    name: String,
    source: String? = nil,
    sourceListId: String? = nil
  ) -> UserPlaylist {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let playlist = UserPlaylist(
      name: trimmed.isEmpty ? "新建歌单" : trimmed,
      source: source,
      sourceListId: sourceListId
    )
    playlists.append(playlist)
    save()
    return playlist
  }

  /// 整单更新歌曲（收藏歌单重复时确认更新，对照 Android syncSourceList 的整单替换）
  func replaceSongs(in id: String, with songs: [MusicInfo]) {
    guard let index = index(of: id) else { return }
    playlists[index].songs = songs
    save()
  }

  func rename(_ id: String, to name: String) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard id != Self.defaultID, !trimmed.isEmpty, let index = index(of: id) else { return }
    playlists[index].name = trimmed
    save()
  }

  func delete(_ id: String) {
    guard id != Self.defaultID, let index = index(of: id), !playlists[index].isLoved else { return }
    playlists.remove(at: index)
    save()
  }

  // MARK: - S4 列表组织（对照 Android MyList/utils.ts + listAction）

  /// 排序列表歌曲并持久化（调 ListOrganize.sort）
  func sortList(id: String, field: SortField, direction: SortDirection) {
    guard let listIndex = index(of: id) else { return }
    playlists[listIndex].songs = ListOrganize.sort(
      playlists[listIndex].songs,
      field: field,
      direction: direction
    )
    save()
  }

  /// 去重：每个重复组保留第一首（keepFirst=false 保留最后一首），返回移除数量
  @discardableResult
  func dedupe(id: String, keepFirst: Bool = true) -> Int {
    guard let listIndex = index(of: id) else { return 0 }
    let songs = playlists[listIndex].songs
    var removeIndices = Set<Int>()
    for group in ListOrganize.duplicateGroups(songs) {
      let indices = group.compactMap { member in
        songs.firstIndex(where: { key($0) == key(member) })
      }
      guard let keep = keepFirst ? indices.min() : indices.max() else { continue }
      removeIndices.formUnion(indices.filter { $0 != keep })
    }
    guard !removeIndices.isEmpty else { return 0 }
    playlists[listIndex].songs = songs.enumerated()
      .filter { !removeIndices.contains($0.offset) }
      .map(\.element)
    save()
    return removeIndices.count
  }

  /// 移动歌曲：源列表移除，目标列表按 addMusicLocationType（top/bottom）插入；
  /// 目标已存在同曲时仅从源移除（对照 Android moveMusic）
  func move(_ song: MusicInfo, from sourceID: String, to targetID: String, locationType: String = "top") {
    guard sourceID != targetID,
          let sourceIndex = index(of: sourceID),
          let targetIndex = index(of: targetID),
          let songIndex = playlists[sourceIndex].songs.firstIndex(where: { key($0) == key(song) }) else {
      return
    }
    playlists[sourceIndex].songs.remove(at: songIndex)
    if !playlists[targetIndex].songs.contains(where: { key($0) == key(song) }) {
      if locationType == "bottom" {
        playlists[targetIndex].songs.append(song)
      } else {
        playlists[targetIndex].songs.insert(song, at: 0)
      }
    }
    save()
  }

  func move(_ songs: [MusicInfo], from sourceID: String, to targetIDs: [String], locationType: String = "top") {
    guard let sourceIndex = index(of: sourceID) else { return }
    let targetIndices = targetIDs.compactMap { targetID -> Int? in
      guard targetID != sourceID, let targetIndex = index(of: targetID), targetIndex != sourceIndex else {
        return nil
      }
      return targetIndex
    }
    guard !targetIndices.isEmpty else { return }
    var moved = false
    for song in songs {
      guard let songIndex = playlists[sourceIndex].songs.firstIndex(where: { key($0) == key(song) }) else {
        continue
      }
      playlists[sourceIndex].songs.remove(at: songIndex)
      moved = true
      for targetIndex in targetIndices {
        guard !playlists[targetIndex].songs.contains(where: { key($0) == key(song) }) else { continue }
        if locationType == "bottom" {
          playlists[targetIndex].songs.append(song)
        } else {
          playlists[targetIndex].songs.insert(song, at: 0)
        }
      }
    }
    if moved { save() }
  }

  /// 调整歌曲位置（0 基下标，越界钳制）
  func updatePosition(id: String, song: MusicInfo, toIndex: Int) {
    guard let listIndex = index(of: id),
          let songIndex = playlists[listIndex].songs.firstIndex(where: { key($0) == key(song) }) else {
      return
    }
    var songs = playlists[listIndex].songs
    let item = songs.remove(at: songIndex)
    songs.insert(item, at: min(max(toIndex, 0), songs.count))
    playlists[listIndex].songs = songs
    save()
  }

  /// 用户列表排序，采用 SwiftUI move(fromOffsets:toOffset:) 约定（to 为移除前下标）
  func reorderLists(from source: Int, to destination: Int) {
    let users = userPlaylists
    guard users.indices.contains(source),
          destination >= 0, destination <= users.count,
          source != destination else { return }
    var reordered = users
    let item = reordered.remove(at: source)
    let target = destination > source ? destination - 1 : destination
    reordered.insert(item, at: min(target, reordered.count))
    var iterator = reordered.makeIterator()
    playlists = playlists.map { playlist in
      isUserPlaylist(playlist) ? (iterator.next() ?? playlist) : playlist
    }
    save()
  }

  func add(_ song: MusicInfo, to id: String) {
    guard let index = index(of: id) else { return }
    guard !playlists[index].songs.contains(where: { key($0) == key(song) }) else { return }
    playlists[index].songs.append(song)
    save()
  }

  func add(_ songs: [MusicInfo], to targetIDs: [String], locationType: String = "bottom") {
    let targetIndices = targetIDs.compactMap { index(of: $0) }
    guard !targetIndices.isEmpty else { return }
    var added = false
    for targetIndex in targetIndices {
      for song in songs {
        guard !playlists[targetIndex].songs.contains(where: { key($0) == key(song) }) else { continue }
        if locationType == "bottom" {
          playlists[targetIndex].songs.append(song)
        } else {
          playlists[targetIndex].songs.insert(song, at: 0)
        }
        added = true
      }
    }
    if added { save() }
  }

  func remove(_ song: MusicInfo, from id: String) {
    guard let index = index(of: id),
          let songIndex = playlists[index].songs.firstIndex(where: { key($0) == key(song) }) else {
      return
    }
    playlists[index].songs.remove(at: songIndex)
    save()
  }

  func contains(_ song: MusicInfo, in id: String) -> Bool {
    playlist(id: id)?.songs.contains { key($0) == key(song) } ?? false
  }

  func recordRecent(_ song: MusicInfo) {
    recent.removeAll { key($0) == key(song) }
    recent.insert(song, at: 0)
    if recent.count > recentLimit {
      recent = Array(recent.prefix(recentLimit))
    }
    save()
  }

  func clearRecent() {
    recent.removeAll()
    save()
  }

  var snapshot: UserLibrarySnapshot {
    UserLibrarySnapshot(playlists: playlists, recent: recent)
  }

  @discardableResult
  func merge(_ remote: UserLibrarySnapshot) -> (playlists: Int, songs: Int) {
    var addedPlaylists = 0
    var addedSongs = 0

    for remotePlaylist in remote.playlists {
      if remotePlaylist.isLoved || remotePlaylist.id == Self.loveID {
        guard let index = loveListIndex else { continue }
        for song in remotePlaylist.songs where !contains(song, in: playlists[index]) {
          playlists[index].songs.append(song)
          addedSongs += 1
        }
      } else if let index = index(of: remotePlaylist.id) {
        for song in remotePlaylist.songs where !contains(song, in: playlists[index]) {
          playlists[index].songs.append(song)
          addedSongs += 1
        }
      } else {
        playlists.append(remotePlaylist)
        addedPlaylists += 1
        addedSongs += remotePlaylist.songs.count
      }
    }

    let newRecent = remote.recent.filter { song in
      !recent.contains { key($0) == key(song) }
    }
    recent.append(contentsOf: newRecent)
    if recent.count > recentLimit {
      recent = Array(recent.prefix(recentLimit))
    }

    save()
    return (addedPlaylists, addedSongs)
  }

  func replace(with remote: UserLibrarySnapshot) {
    playlists = remote.playlists
    if !playlists.contains(where: { $0.isLoved }) {
      playlists.insert(UserPlaylist(id: Self.loveID, name: "我的收藏", isLoved: true), at: 0)
    }
    ensureDefaultList()
    recent = Array(remote.recent.prefix(recentLimit))
    save()
  }

  private func isUserPlaylist(_ playlist: UserPlaylist) -> Bool {
    !playlist.isLoved && playlist.id != Self.defaultID
  }

  /// 保证 default 试听列表存在（紧随 love 之后；love 保持首位以兼容旧快照消费方）
  private func ensureDefaultList() {
    guard !playlists.contains(where: { $0.id == Self.defaultID }) else { return }
    playlists.insert(
      UserPlaylist(id: Self.defaultID, name: "试听列表"),
      at: min(1, playlists.count)
    )
  }

  private func contains(_ song: MusicInfo, in playlist: UserPlaylist) -> Bool {
    playlist.songs.contains { key($0) == key(song) }
  }

  private var loveListIndex: Int? {
    playlists.firstIndex(where: { $0.isLoved })
  }

  private func index(of id: String) -> Int? {
    if id == Self.loveID, let index = loveListIndex { return index }
    return playlists.firstIndex(where: { $0.id == id })
  }

  private func playlist(at index: Int) -> UserPlaylist {
    playlists[index]
  }

  private func key(_ song: MusicInfo) -> String {
    "\(song.source)#\(song.id)"
  }

  private var dataURL: URL {
    directory.appendingPathComponent("library.json")
  }

  private func load() {
    var data = UserLibrarySnapshot()
    if let raw = try? Data(contentsOf: dataURL),
       let decoded = try? JSONDecoder().decode(UserLibrarySnapshot.self, from: raw) {
      data = decoded
    }
    if !data.playlists.contains(where: { $0.isLoved }) {
      data.playlists.insert(UserPlaylist(id: Self.loveID, name: "我的收藏", isLoved: true), at: 0)
    }
    playlists = data.playlists
    ensureDefaultList()
    recent = data.recent
  }

  private func save() {
    let data = snapshot
    guard let raw = try? JSONEncoder().encode(data) else { return }
    try? raw.write(to: dataURL, options: .atomic)
  }
}

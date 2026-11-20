import Foundation

@MainActor
final class UserLibraryStore: ObservableObject {
  static let loveID = "loved"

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

  var userPlaylists: [UserPlaylist] {
    playlists
      .filter { !$0.isLoved }
      .sorted { $0.createdAt < $1.createdAt }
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
    guard !trimmed.isEmpty, let index = index(of: id) else { return }
    playlists[index].name = trimmed
    save()
  }

  func delete(_ id: String) {
    guard let index = index(of: id), !playlists[index].isLoved else { return }
    playlists.remove(at: index)
    save()
  }

  func add(_ song: MusicInfo, to id: String) {
    guard let index = index(of: id) else { return }
    guard !playlists[index].songs.contains(where: { key($0) == key(song) }) else { return }
    playlists[index].songs.append(song)
    save()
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
    recent = Array(remote.recent.prefix(recentLimit))
    save()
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
    recent = data.recent
  }

  private func save() {
    let data = snapshot
    guard let raw = try? JSONEncoder().encode(data) else { return }
    try? raw.write(to: dataURL, options: .atomic)
  }
}

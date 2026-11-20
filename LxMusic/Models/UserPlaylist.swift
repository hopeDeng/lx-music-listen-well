import Foundation

struct UserPlaylist: Codable, Identifiable, Equatable {
  let id: String
  var name: String
  var songs: [MusicInfo]
  var createdAt: Date
  var isLoved: Bool
  /// 收藏在线歌单时记录的音源（对照 Android createList 的 source）
  var source: String?
  /// 收藏在线歌单时记录的源歌单 ID（对照 Android createList 的 sourceListId）
  var sourceListId: String?

  init(
    id: String = UUID().uuidString,
    name: String,
    songs: [MusicInfo] = [],
    createdAt: Date = Date(),
    isLoved: Bool = false,
    source: String? = nil,
    sourceListId: String? = nil
  ) {
    self.id = id
    self.name = name
    self.songs = songs
    self.createdAt = createdAt
    self.isLoved = isLoved
    self.source = source
    self.sourceListId = sourceListId
  }
}

import Foundation

struct UserPlaylist: Codable, Identifiable, Equatable {
  let id: String
  var name: String
  var songs: [MusicInfo]
  var createdAt: Date
  var isLoved: Bool

  init(
    id: String = UUID().uuidString,
    name: String,
    songs: [MusicInfo] = [],
    createdAt: Date = Date(),
    isLoved: Bool = false
  ) {
    self.id = id
    self.name = name
    self.songs = songs
    self.createdAt = createdAt
    self.isLoved = isLoved
  }
}

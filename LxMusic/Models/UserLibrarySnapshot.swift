import Foundation

struct UserLibrarySnapshot: Codable, Equatable {
  var playlists: [UserPlaylist]
  var recent: [MusicInfo]

  init(playlists: [UserPlaylist] = [], recent: [MusicInfo] = []) {
    self.playlists = playlists
    self.recent = recent
  }
}

import Foundation

struct OnlineSong: Equatable, Identifiable {
  let id: String
  let name: String
  let singer: String
  let source: String
  let interval: String?
  let albumName: String?
  let picUrl: String?
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String) {
    self.raw = raw
    name = raw["name"]?.stringValue ?? ""
    singer = raw["singer"]?.stringValue ?? ""
    source = raw["source"]?.stringValue ?? fallbackSource
    interval = raw["interval"]?.stringValue
    albumName = raw["albumName"]?.stringValue
    picUrl = (raw["img"] ?? raw["picUrl"])?.stringValue
    id = (raw["songmid"] ?? raw["hash"])?.stringValue
      ?? "\(source)_\(name)_\(singer)"
  }
}

struct OnlineSongList: Equatable, Identifiable {
  let id: String
  let name: String
  let author: String?
  let img: String?
  let total: Int?
  let playCount: String?
  let source: String
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String) {
    self.raw = raw
    name = raw["name"]?.stringValue ?? ""
    author = raw["author"]?.stringValue
    img = raw["img"]?.stringValue
    total = raw["total"]?.intValue
    playCount = (raw["playCount"] ?? raw["play_count"])?.stringValue
    source = raw["source"]?.stringValue ?? fallbackSource
    id = raw["id"]?.stringValue ?? "\(source)_\(name)"
  }
}

struct OnlineBoard: Equatable, Identifiable {
  let id: String
  let name: String
  let bangid: String
  let source: String
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String) {
    self.raw = raw
    name = raw["name"]?.stringValue ?? ""
    bangid = raw["bangid"]?.stringValue ?? raw["id"]?.stringValue ?? ""
    source = raw["source"]?.stringValue ?? fallbackSource
    id = bangid.isEmpty ? "\(source)_\(name)" : "\(source)-\(bangid)"
  }
}

struct OnlineSearchResult: Equatable {
  let list: [OnlineSong]
  let allPage: Int
  let total: Int
  let limit: Int
  let source: String
}

struct OnlineBoardListResult: Equatable {
  let list: [OnlineBoard]
  let source: String
}

struct OnlineSongListResult: Equatable {
  let list: [OnlineSongList]
  let allPage: Int
  let total: Int
  let limit: Int
  let source: String
}

struct OnlineTag: Equatable, Identifiable {
  let id: String
  let name: String
  let source: String
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String) {
    self.raw = raw
    name = raw["name"]?.stringValue ?? ""
    source = raw["source"]?.stringValue ?? fallbackSource
    id = raw["id"]?.stringValue ?? raw["name"]?.stringValue ?? ""
  }
}

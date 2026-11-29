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
    picUrl = raw["img"]?.stringValue
      ?? raw["picUrl"]?.stringValue
      ?? raw["pic"]?.stringValue
      ?? raw["cover"]?.stringValue
    id = (raw["songmid"] ?? raw["hash"])?.stringValue
      ?? "\(source)_\(name)_\(singer)"
  }

  /// 本地/收藏歌曲 → 列表行模型（我的列表复用 OnlineListView）。
  /// songmid 固定为 MusicInfo.id，保证行标识与播放队列下标映射一致。
  init(musicInfo: MusicInfo) {
    var raw = musicInfo.meta
    raw["name"] = .string(musicInfo.name)
    raw["singer"] = .string(musicInfo.singer)
    raw["source"] = .string(musicInfo.source)
    raw["songmid"] = .string(musicInfo.id)
    if let interval = musicInfo.interval { raw["interval"] = .string(interval) }
    if let albumName = musicInfo.albumName { raw["albumName"] = .string(albumName) }
    if let picUrl = musicInfo.picUrl { raw["img"] = .string(picUrl) }
    self.init(raw: raw, fallbackSource: musicInfo.source)
  }
}

extension OnlineSong {
  func detailPageURL() -> URL? {
    let mid = (raw["songmid"] ?? raw["songId"])?.stringValue ?? id
    switch source {
    case "kw":
      return URL(string: "http://www.kuwo.cn/play_detail/\(mid)")
    case "kg":
      let hash = raw["hash"]?.stringValue ?? mid
      let albumId = raw["albumId"]?.stringValue ?? ""
      return URL(string: "https://www.kugou.com/song/#hash=\(hash)&album_id=\(albumId)")
    case "tx":
      return URL(string: "https://y.qq.com/n/yqq/song/\(mid).html")
    case "wy":
      return URL(string: "https://music.163.com/#/song?id=\(mid)")
    case "mg":
      let copyrightId = raw["copyrightId"]?.stringValue ?? mid
      return URL(string: "http://music.migu.cn/v3/music/song/\(copyrightId)")
    default:
      return nil
    }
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

struct OnlineArtistInfo: Equatable, Identifiable {
  let id: String
  let label: String
  let value: String

  init(raw: [String: JSONValue]) {
    let label = raw["label"]?.stringValue ?? ""
    let value = raw["value"]?.stringValue ?? ""
    self.init(label: label, value: value)
  }

  init(label: String, value: String) {
    self.id = "\(label)-\(value)"
    self.label = label
    self.value = value
  }
}

struct OnlineArtist: Equatable, Identifiable {
  let id: String
  let name: String
  let img: String?
  let desc: String?
  let infos: [OnlineArtistInfo]
  let source: String
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String) {
    self.raw = raw
    name = raw["name"]?.stringValue ?? ""
    img = raw["img"]?.stringValue ?? raw["picUrl"]?.stringValue ?? raw["cover"]?.stringValue
    desc = raw["desc"]?.stringValue
    source = raw["source"]?.stringValue ?? fallbackSource
    infos = (raw["infos"]?.arrayValue ?? []).map { OnlineArtistInfo(raw: $0.objectValue ?? [:]) }
      .filter { !$0.label.isEmpty && !$0.value.isEmpty }
    id = raw["id"]?.stringValue ?? raw["name"]?.stringValue ?? "\(source)_\(name)"
  }

  init(
    id: String,
    name: String,
    img: String?,
    desc: String?,
    infos: [OnlineArtistInfo],
    source: String,
    raw: [String: JSONValue]
  ) {
    self.id = id
    self.name = name
    self.img = img
    self.desc = desc
    self.infos = infos
    self.source = source
    self.raw = raw
  }

  var legacyObject: [String: Any] {
    var object: [String: Any] = [
      "id": id,
      "name": name,
      "source": source,
      "infos": infos.map { ["label": $0.label, "value": $0.value] },
    ]
    if let img { object["img"] = img }
    if let desc { object["desc"] = desc }
    return object
  }
}

struct OnlineArtistDetail: Equatable {
  let id: String
  let name: String
  let img: String?
  let desc: String?
  let infos: [OnlineArtistInfo]
  let source: String
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String, fallback: OnlineArtist? = nil) {
    self.raw = raw
    let infos = (raw["infos"]?.arrayValue ?? []).map { OnlineArtistInfo(raw: $0.objectValue ?? [:]) }
      .filter { !$0.label.isEmpty && !$0.value.isEmpty && $0.label != "简介" }
    id = raw["id"]?.stringValue ?? fallback?.id ?? raw["name"]?.stringValue ?? fallback?.name ?? ""
    name = raw["name"]?.stringValue ?? fallback?.name ?? ""
    img = raw["img"]?.stringValue ?? raw["picUrl"]?.stringValue ?? raw["cover"]?.stringValue ?? fallback?.img
    desc = raw["desc"]?.stringValue ?? fallback?.desc
    source = raw["source"]?.stringValue ?? fallback?.source ?? fallbackSource
    let fallbackInfos = (fallback?.infos ?? []).filter { $0.label != "简介" }
    self.infos = infos.isEmpty ? fallbackInfos : infos
  }
}

struct OnlineArtistSearchResult: Equatable {
  let list: [OnlineArtist]
  let allPage: Int
  let total: Int
  let limit: Int
  let source: String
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

struct OnlineSongListInfo: Equatable {
  let name: String?
  let img: String?
  let desc: String?
  let author: String?
  let playCount: String?

  init(raw: [String: JSONValue]?) {
    name = Self.text(raw?["name"])
    img = Self.text(raw?["img"])
    desc = Self.text(raw?["desc"])
    author = Self.text(raw?["author"])
    playCount = Self.text(raw?["play_count"] ?? raw?["playCount"])
  }

  private static func text(_ value: JSONValue?) -> String? {
    guard let text = value?.stringValue else { return nil }
    let cleaned = clean(text).trimmingCharacters(in: .whitespacesAndNewlines)
    return cleaned.isEmpty ? nil : cleaned
  }

  private static func clean(_ text: String) -> String {
    var value = text
    for tag in ["<br>", "<br/>", "<br />", "</p>", "</div>"] {
      value = value.replacingOccurrences(of: tag, with: "\n", options: .caseInsensitive)
    }
    value = value.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    let entities = [
      "&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
      "&quot;": "\"", "&#39;": "'", "&apos;": "'",
    ]
    for (entity, replacement) in entities {
      value = value.replacingOccurrences(of: entity, with: replacement, options: .caseInsensitive)
    }
    let lines = value.components(separatedBy: .newlines)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    return lines.joined(separator: "\n")
  }
}

struct OnlineSongListDetail: Equatable {
  let list: [OnlineSong]
  let allPage: Int
  let total: Int
  let limit: Int
  let source: String
  let info: OnlineSongListInfo?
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

/// M/store/songlist/state.ts TagInfo：tags（分组）与 hotTag（顶层热门列表）。
struct OnlineSongListTagInfo: Equatable {
  let tags: [OnlineTag]
  let hotTag: [OnlineTag]
}

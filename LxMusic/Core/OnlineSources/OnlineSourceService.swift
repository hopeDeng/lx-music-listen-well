import Foundation

enum OnlineSourceError: LocalizedError, Equatable {
  case javascript(String)
  case invalidResponse

  var errorDescription: String? {
    switch self {
    case .javascript(let message):
      return "在线源返回错误：\(message)"
    case .invalidResponse:
      return "在线源返回了无法解析的数据"
    }
  }
}

final class OnlineSourceService {
  private struct Envelope: Decodable {
    let ok: Bool
    let result: JSONValue?
    let error: String?
  }

  private let runtime: MusicSDKCalling
  /// 暴露给设置页 MetaCache 组（计数/清除）。
  let cache: OnlineSourceCache

  init(runtime: MusicSDKCalling, cache: OnlineSourceCache) {
    self.runtime = runtime
    self.cache = cache
  }

  func search(source: String, text: String, page: Int, limit: Int = 30) async throws -> OnlineSearchResult {
    let value = try await invoke(
      cacheKey: "search|\(source)|\(page)|\(limit)|\(text)",
      source: source,
      module: "musicSearch",
      method: "search",
      arguments: [text, page, limit]
    )
    let object = try objectValue(value)
    let songs = songs(from: object["list"], source: source)
    return OnlineSearchResult(
      list: songs,
      allPage: object["allPage"]?.intValue ?? 1,
      total: object["total"]?.intValue ?? songs.count,
      limit: object["limit"]?.intValue ?? limit,
      source: object["source"]?.stringValue ?? source
    )
  }

  func tipSearch(keyword: String) async throws -> [String] {
    let value = try await invoke(
      cacheKey: "tip|\(keyword)",
      source: "kw",
      module: "tipSearch",
      method: "search",
      arguments: [keyword]
    )
    return value.arrayValue?.compactMap(\.stringValue) ?? []
  }

  func hotSearch(source: String) async throws -> [String] {
    let value = try await invoke(
      cacheKey: "hot|\(source)",
      source: source,
      module: "hotSearch",
      method: "getList",
      arguments: []
    )
    let object = try objectValue(value)
    return object["list"]?.arrayValue?.compactMap(\.stringValue) ?? []
  }

  func boards(source: String) async throws -> OnlineBoardListResult {
    let value = try await invoke(
      cacheKey: "boards|\(source)",
      source: source,
      module: "leaderboard",
      method: "getBoards",
      arguments: []
    )
    if let array = value.arrayValue {
      return OnlineBoardListResult(
        list: array.map { OnlineBoard(raw: $0.objectValue ?? [:], fallbackSource: source) },
        source: source
      )
    }
    let object = try objectValue(value)
    return OnlineBoardListResult(
      list: (object["list"]?.arrayValue ?? []).map {
        OnlineBoard(raw: $0.objectValue ?? [:], fallbackSource: source)
      },
      source: object["source"]?.stringValue ?? source
    )
  }

  func boardSongs(source: String, bangid: String, page: Int, limit: Int = 30) async throws -> OnlineSearchResult {
    let value = try await invoke(
      cacheKey: "board|\(source)|\(bangid)|\(page)",
      source: source,
      module: "leaderboard",
      method: "getList",
      arguments: [bangid, page]
    )
    return try searchResult(from: value, source: source, fallbackLimit: limit)
  }

  func songListSearch(source: String, text: String, page: Int, limit: Int = 20) async throws -> OnlineSongListResult {
    let value = try await invoke(
      cacheKey: "songlist-search|\(source)|\(page)|\(limit)|\(text)",
      source: source,
      module: "songList",
      method: "search",
      arguments: [text, page, limit]
    )
    let object = try objectValue(value)
    let lists = (object["list"]?.arrayValue ?? []).map {
      OnlineSongList(raw: $0.objectValue ?? [:], fallbackSource: source)
    }
    let total = object["total"]?.intValue ?? lists.count
    let effectiveLimit = object["limit"]?.intValue ?? limit
    return OnlineSongListResult(
      list: lists,
      allPage: max(1, Int(ceil(Double(total) / Double(max(effectiveLimit, 1))))),
      total: total,
      limit: effectiveLimit,
      source: object["source"]?.stringValue ?? source
    )
  }

  func songListTags(source: String) async throws -> OnlineSongListTagInfo {
    let value = try await invoke(
      cacheKey: "songlist-tags|\(source)",
      source: source,
      module: "songList",
      method: "getTags",
      arguments: []
    )
    let object = try objectValue(value)
    var tags: [OnlineTag] = []
    for group in object["tags"]?.arrayValue ?? [] {
      let groupObject = group.objectValue ?? [:]
      if let children = groupObject["list"]?.arrayValue, !children.isEmpty {
        tags += children.map {
          OnlineTag(raw: $0.objectValue ?? [:], fallbackSource: source)
        }
      } else {
        tags.append(OnlineTag(raw: groupObject, fallbackSource: source))
      }
    }
    let hotTag = (object["hotTag"]?.arrayValue ?? []).map {
      OnlineTag(raw: $0.objectValue ?? [:], fallbackSource: source)
    }
    return OnlineSongListTagInfo(tags: tags, hotTag: hotTag)
  }

  func songListByTag(
    source: String,
    sortId: String,
    tagId: String,
    page: Int,
    limit: Int = 20
  ) async throws -> OnlineSongListResult {
    let value = try await invoke(
      cacheKey: "songlist-tag|\(source)|\(sortId)|\(tagId)|\(page)",
      source: source,
      module: "songList",
      method: "getList",
      arguments: [sortId, tagId, page]
    )
    let object = try objectValue(value)
    let lists = (object["list"]?.arrayValue ?? []).map {
      OnlineSongList(raw: $0.objectValue ?? [:], fallbackSource: source)
    }
    let total = object["total"]?.intValue ?? lists.count
    let effectiveLimit = object["limit"]?.intValue ?? limit
    return OnlineSongListResult(
      list: lists,
      allPage: max(1, Int(ceil(Double(total) / Double(max(effectiveLimit, 1))))),
      total: total,
      limit: effectiveLimit,
      source: object["source"]?.stringValue ?? source
    )
  }

  func comments(
    source: String,
    song: MusicInfo,
    page: Int,
    limit: Int = 15,
    hot: Bool
  ) async throws -> OnlineCommentPage {
    let value = try await invoke(
      cacheKey: nil,
      source: source,
      module: "comment",
      method: hot ? "getHotComment" : "getComment",
      arguments: [song.legacyObject, page, limit]
    )
    let object = try objectValue(value)
    let comments = (object["comments"]?.arrayValue ?? []).compactMap {
      OnlineComment(raw: $0.objectValue ?? [:])
    }
    let total = object["total"]?.intValue ?? comments.count
    let currentPage = object["page"]?.intValue ?? page
    let maxPage = object["maxPage"]?.intValue ?? 1
    return OnlineCommentPage(
      comments: comments,
      total: total,
      page: currentPage,
      hasMore: currentPage < maxPage
    )
  }

  func songListDetail(source: String, id: String, page: Int, limit: Int = 1000) async throws -> OnlineSongListDetail {
    let value = try await invoke(
      cacheKey: "songListDetail|\(source)|\(id)|\(page)|\(limit)",
      source: source,
      module: "songList",
      method: "getListDetail",
      arguments: [id, page]
    )
    let object = try objectValue(value)
    let songs = songs(from: object["list"], source: source)
    let total = object["total"]?.intValue ?? songs.count
    let responseLimit = object["limit"]?.intValue ?? limit
    let allPage = object["allPage"]?.intValue
      ?? max(1, Int(ceil(Double(total) / Double(max(responseLimit, 1)))))
    return OnlineSongListDetail(
      list: songs,
      allPage: allPage,
      total: total,
      limit: responseLimit,
      source: object["source"]?.stringValue ?? source,
      info: object["info"]?.objectValue.map(OnlineSongListInfo.init(raw:))
    )
  }

  private func searchResult(from value: JSONValue, source: String, fallbackLimit: Int) throws -> OnlineSearchResult {
    let object = try objectValue(value)
    let songs = songs(from: object["list"], source: source)
    let total = object["total"]?.intValue ?? songs.count
    let limit = object["limit"]?.intValue ?? fallbackLimit
    let allPage = object["allPage"]?.intValue
      ?? max(1, Int(ceil(Double(total) / Double(max(limit, 1)))))
    return OnlineSearchResult(
      list: songs,
      allPage: allPage,
      total: total,
      limit: limit,
      source: object["source"]?.stringValue ?? source
    )
  }

  private func songs(from value: JSONValue?, source: String) -> [OnlineSong] {
    (value?.arrayValue ?? []).map {
      OnlineSong(raw: $0.objectValue ?? [:], fallbackSource: source)
    }
  }

  private func objectValue(_ value: JSONValue) throws -> [String: JSONValue] {
    guard let object = value.objectValue else { throw OnlineSourceError.invalidResponse }
    return object
  }

  private func invoke(
    cacheKey: String?,
    source: String,
    module: String,
    method: String,
    arguments: [Any]
  ) async throws -> JSONValue {
    let json: String
    if let cacheKey = cacheKey, let cached = cache.value(for: cacheKey) {
      json = cached
    } else {
      json = try await runtime.call(
        source: source,
        module: module,
        method: method,
        arguments: arguments
      )
      if let cacheKey = cacheKey {
        cache.set(json, for: cacheKey)
      }
    }

    let envelope = try JSONDecoder().decode(Envelope.self, from: Data(json.utf8))
    guard envelope.ok else {
      throw OnlineSourceError.javascript(envelope.error ?? "unknown")
    }
    return envelope.result ?? .null
  }
}

protocol OnlineSearching {
  func search(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSearchResult
  func tipSearch(keyword: String) async throws -> [String]
  func hotSearch(source: String) async throws -> [String]
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult
}

protocol OnlineBoardProviding {
  func boards(source: String) async throws -> OnlineBoardListResult
  func boardSongs(source: String, bangid: String, page: Int, limit: Int) async throws -> OnlineSearchResult
}

protocol OnlineCommentProviding {
  func comments(
    source: String,
    song: MusicInfo,
    page: Int,
    limit: Int,
    hot: Bool
  ) async throws -> OnlineCommentPage
}

protocol OnlineSongListProviding {
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult
  func songListTags(source: String) async throws -> OnlineSongListTagInfo
  func songListByTag(
    source: String, sortId: String, tagId: String, page: Int, limit: Int
  ) async throws -> OnlineSongListResult
  func songListDetail(source: String, id: String, page: Int, limit: Int) async throws -> OnlineSongListDetail
}

extension OnlineSourceService: OnlineSearching, OnlineBoardProviding, OnlineSongListProviding, OnlineCommentProviding {}

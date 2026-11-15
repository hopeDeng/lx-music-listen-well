import Foundation

struct MusicInfo: Codable, Equatable, Identifiable {
  let id: String
  let name: String
  let singer: String
  let source: String
  let interval: String?
  let albumName: String?
  let picUrl: String?
  let meta: [String: JSONValue]

  init(
    id: String,
    name: String,
    singer: String,
    source: String,
    interval: String? = nil,
    albumName: String? = nil,
    picUrl: String? = nil,
    meta: [String: JSONValue] = [:]
  ) {
    self.id = id
    self.name = name
    self.singer = singer
    self.source = source
    self.interval = interval
    self.albumName = albumName
    self.picUrl = picUrl
    self.meta = meta
  }

  init(onlineSong: OnlineSong) {
    self.init(
      id: onlineSong.id,
      name: onlineSong.name,
      singer: onlineSong.singer,
      source: onlineSong.source,
      interval: onlineSong.interval,
      albumName: onlineSong.albumName,
      picUrl: onlineSong.picUrl,
      meta: onlineSong.raw
    )
  }

  var legacyObject: [String: Any] {
    var object = meta.mapValues { $0.anyValue }
    object["name"] = name
    object["singer"] = singer
    object["source"] = source

    let songmid = (meta["songmid"] ?? meta["songId"])?.stringValue ?? id
    object["songmid"] = songmid
    object["songId"] = meta["songId"]?.stringValue ?? songmid

    object["interval"] = interval ?? meta["interval"]?.stringValue ?? "00:00"
    object["albumName"] = albumName ?? meta["albumName"]?.stringValue ?? ""
    object["img"] = picUrl ?? meta["img"]?.stringValue ?? ""
    object["typeUrl"] = meta["typeUrl"]?.anyValue ?? [String: Any]()
    if object["types"] == nil, let types = meta["qualitys"] { object["types"] = types.anyValue }
    if object["_types"] == nil, let types = meta["_qualitys"] { object["_types"] = types.anyValue }
    return object
  }

  var jsonObject: [String: Any] {
    var object: [String: Any] = [
      "id": id,
      "name": name,
      "singer": singer,
      "source": source,
    ]
    if let interval = interval { object["interval"] = interval }
    if let albumName = albumName { object["albumName"] = albumName }
    if let picUrl = picUrl { object["picUrl"] = picUrl }
    object["meta"] = meta.mapValues { $0.anyValue }
    return object
  }
}

enum JSONValue: Codable, Equatable {
  case string(String)
  case number(Double)
  case bool(Bool)
  case array([JSONValue])
  case object([String: JSONValue])
  case null

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else if let value = try? container.decode([String: JSONValue].self) {
      self = .object(value)
    } else {
      self = .null
    }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let value): try container.encode(value)
    case .number(let value): try container.encode(value)
    case .bool(let value): try container.encode(value)
    case .array(let value): try container.encode(value)
    case .object(let value): try container.encode(value)
    case .null: try container.encodeNil()
    }
  }

  var anyValue: Any {
    switch self {
    case .string(let value): return value
    case .number(let value): return value
    case .bool(let value): return value
    case .array(let value): return value.map { $0.anyValue }
    case .object(let value): return value.mapValues { $0.anyValue }
    case .null: return NSNull()
    }
  }

  var stringValue: String? {
    switch self {
    case .string(let value): return value
    case .number(let value):
      return value == value.rounded() ? String(Int(value)) : String(value)
    case .bool(let value): return value ? "true" : "false"
    default: return nil
    }
  }

  var intValue: Int? {
    switch self {
    case .number(let value): return Int(value)
    case .string(let value): return Int(value)
    default: return nil
    }
  }

  var boolValue: Bool? {
    if case .bool(let value) = self { return value }
    return nil
  }

  var arrayValue: [JSONValue]? {
    if case .array(let value) = self { return value }
    return nil
  }

  var objectValue: [String: JSONValue]? {
    if case .object(let value) = self { return value }
    return nil
  }
}

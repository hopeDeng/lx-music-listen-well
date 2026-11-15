import Foundation

struct MusicInfo: Codable, Equatable, Identifiable {
  let id: String
  let name: String
  let singer: String
  let source: String
  let interval: String?
  let meta: [String: JSONValue]

  var jsonObject: [String: Any] {
    var object: [String: Any] = [
      "id": id,
      "name": name,
      "singer": singer,
      "source": source,
    ]
    if let interval = interval {
      object["interval"] = interval
    }
    object["meta"] = meta.mapValues { $0.anyValue }
    return object
  }
}

enum JSONValue: Codable, Equatable {
  case string(String)
  case number(Double)
  case bool(Bool)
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
    } else {
      self = .null
    }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let value):
      try container.encode(value)
    case .number(let value):
      try container.encode(value)
    case .bool(let value):
      try container.encode(value)
    case .null:
      try container.encodeNil()
    }
  }

  var anyValue: Any {
    switch self {
    case .string(let value):
      return value
    case .number(let value):
      return value
    case .bool(let value):
      return value
    case .null:
      return NSNull()
    }
  }
}

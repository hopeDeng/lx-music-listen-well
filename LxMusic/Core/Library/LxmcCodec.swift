import Compression
import Foundation

// MARK: - Gzip（标准 RFC1952 容器，与 Android java.util.zip.GZIPOutputStream / node zlib 互通）

enum LxGzipError: Error, Equatable {
  case invalidData
  case bufferFailure
  case checksumMismatch
}

enum LxGzip {
  /// 10 字节头（1f 8b 08 00 …，与 Java GZIPOutputStream 一致）+ raw deflate + CRC32 + ISIZE（小端）
  static func compress(_ data: Data) throws -> Data {
    let deflated = try process(data, decode: false)
    var out = Data([0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
    out.append(deflated)
    var crc = crc32(data).littleEndian
    var isize = UInt32(truncatingIfNeeded: data.count).littleEndian
    withUnsafeBytes(of: &crc) { out.append(contentsOf: $0) }
    withUnsafeBytes(of: &isize) { out.append(contentsOf: $0) }
    return out
  }

  static func decompress(_ data: Data) throws -> Data {
    let bytes = [UInt8](data)
    guard bytes.count >= 18, bytes[0] == 0x1f, bytes[1] == 0x8b, bytes[2] == 8 else {
      throw LxGzipError.invalidData
    }
    let flg = bytes[3]
    var index = 10
    if flg & 0x04 != 0 { // FEXTRA
      guard index + 2 <= bytes.count else { throw LxGzipError.invalidData }
      let xlen = Int(bytes[index]) | (Int(bytes[index + 1]) << 8)
      index += 2 + xlen
    }
    if flg & 0x08 != 0 { // FNAME
      while index < bytes.count, bytes[index] != 0 { index += 1 }
      index += 1
    }
    if flg & 0x10 != 0 { // FCOMMENT
      while index < bytes.count, bytes[index] != 0 { index += 1 }
      index += 1
    }
    if flg & 0x02 != 0 { index += 2 } // FHCRC
    guard index + 8 <= bytes.count else { throw LxGzipError.invalidData }

    let payload = data.subdata(in: index..<(data.count - 8))
    let expectedCRC = le32(bytes, data.count - 8)
    let expectedSize = le32(bytes, data.count - 4)
    let inflated = try process(payload, decode: true, expectedSize: expectedSize, expectedCRC: expectedCRC)
    guard crc32(inflated) == expectedCRC, UInt32(truncatingIfNeeded: inflated.count) == expectedSize else {
      throw LxGzipError.checksumMismatch
    }
    return inflated
  }

  // MARK: Private

  /// COMPRESSION_ZLIB 即 raw deflate（RFC1951），不含 zlib 头尾
  private static func process(
    _ data: Data,
    decode: Bool,
    expectedSize: UInt32 = 0,
    expectedCRC: UInt32 = 0
  ) throws -> Data {
    let src = UnsafeMutablePointer<UInt8>.allocate(capacity: max(1, data.count))
    defer { src.deallocate() }
    if !data.isEmpty { data.copyBytes(to: src, count: data.count) }

    var capacity = decode ? max(1024, data.count * 4) : max(64, data.count + data.count / 255 + 64)
    let limit = 1 << 30
    while capacity <= limit {
      let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
      defer { dst.deallocate() }
      let written: Int
      if decode {
        written = compression_decode_buffer(dst, capacity, src, data.count, nil, COMPRESSION_ZLIB)
      } else {
        written = compression_encode_buffer(dst, capacity, src, data.count, nil, COMPRESSION_ZLIB)
      }
      if written > 0 {
        // 缓冲不足时 compression_decode_buffer 返回部分写入（写满缓冲）而非 0，需扩容重试
        if decode, expectedSize > 0, written == capacity, written < Int(expectedSize) {
          capacity *= 2
          continue
        }
        return Data(bytes: dst, count: written)
      }
      // written == 0：输出缓冲不足，或解压结果本身为空
      if decode, expectedSize == 0, expectedCRC == 0 { return Data() }
      capacity *= 2
    }
    throw LxGzipError.bufferFailure
  }

  private static let crcTable: [UInt32] = (0..<256).map { index -> UInt32 in
    var c = UInt32(index)
    for _ in 0..<8 {
      c = (c & 1) != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1
    }
    return c
  }

  static func crc32(_ data: Data) -> UInt32 {
    var c: UInt32 = 0xFFFF_FFFF
    for byte in data {
      c = crcTable[Int((c ^ UInt32(byte)) & 0xFF)] ^ (c >> 8)
    }
    return c ^ 0xFFFF_FFFF
  }

  private static func le32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
    UInt32(bytes[offset])
      | (UInt32(bytes[offset + 1]) << 8)
      | (UInt32(bytes[offset + 2]) << 16)
      | (UInt32(bytes[offset + 3]) << 24)
  }
}

// MARK: - .lxmc 数据模型（对齐 lx-music-mobile / 桌面端 schema）

struct LxmcList: Codable, Equatable {
  let id: String
  let name: String
  var source: String?
  var sourceListId: String?
  var locationUpdateTime: Int?
  var list: [MusicInfo]

  init(
    id: String,
    name: String,
    source: String? = nil,
    sourceListId: String? = nil,
    locationUpdateTime: Int? = nil,
    list: [MusicInfo]
  ) {
    self.id = id
    self.name = name
    self.source = source
    self.sourceListId = sourceListId
    self.locationUpdateTime = locationUpdateTime
    self.list = list
  }
}

enum LxmcDecoded: Equatable {
  case part(LxmcList)
  case all([LxmcList])
}

enum LxmcCodecError: Error, Equatable {
  case invalidFormat
  case unsupportedType(String)
}

// MARK: - .lxmc 编解码

enum LxmcCodec {
  private struct PartEnvelope: Codable {
    let type: String
    let data: LxmcList
  }

  private struct AllEnvelope: Codable {
    let type: String
    let data: [LxmcList]
  }

  private static let encoder: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return encoder
  }()

  private static let decoder = JSONDecoder()

  /// 单列表导出：{"type":"playListPart_v2","data":list} → gzip
  static func encodePart(_ list: LxmcList) throws -> Data {
    let envelope = PartEnvelope(type: "playListPart_v2", data: list)
    return try LxGzip.compress(encoder.encode(envelope))
  }

  /// 全部列表导出：{"type":"playList_v2","data":[...]} → gzip（首两项 default/love）
  static func encodeAll(_ lists: [LxmcList]) throws -> Data {
    let envelope = AllEnvelope(type: "playList_v2", data: lists)
    return try LxGzip.compress(encoder.encode(envelope))
  }

  /// 导入：gzip 或明文 JSON；兼容双重 JSON 序列化；meta 经 JSONValue 直传保留 qualitys/_qualitys/源特定字段
  static func decode(_ data: Data) throws -> LxmcDecoded {
    var plain = data
    if data.starts(with: [0x1f, 0x8b]) {
      plain = try LxGzip.decompress(data)
    }
    var object = try JSONSerialization.jsonObject(with: plain)
    if let string = object as? String {
      object = try JSONSerialization.jsonObject(with: Data(string.utf8))
    }
    guard let dict = object as? [String: Any], let type = dict["type"] as? String else {
      throw LxmcCodecError.invalidFormat
    }
    let normalized = try JSONSerialization.data(withJSONObject: object)
    switch type {
    case "playListPart_v2":
      return .part(try decoder.decode(PartEnvelope.self, from: normalized).data)
    case "playList_v2":
      return .all(try decoder.decode(AllEnvelope.self, from: normalized).data)
    default:
      throw LxmcCodecError.unsupportedType(type)
    }
  }
}
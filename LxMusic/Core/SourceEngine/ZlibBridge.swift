import Compression
import Foundation

/// zlib 信封桥：Compression 框架只提供 raw deflate（COMPRESSION_ZLIB），
/// 这里补标准 zlib 头（0x78 0x9C）与 adler32 大端尾，兼容桌面脚本的标准 zlib 数据。
enum ZlibBridge {
  static let errorDomain = "com.hopedeng.lxmusic.zlib"

  static func deflate(_ data: Data) throws -> Data {
    let raw = try rawDeflate(data)
    var result = Data([0x78, 0x9C])
    result.append(raw)
    let checksum = adler32(data)
    result.append(contentsOf: [
      UInt8((checksum >> 24) & 0xFF),
      UInt8((checksum >> 16) & 0xFF),
      UInt8((checksum >> 8) & 0xFF),
      UInt8(checksum & 0xFF),
    ])
    return result
  }

  static func inflate(_ data: Data) throws -> Data {
    guard data.count >= 2 else {
      throw NSError(domain: errorDomain, code: 1, userInfo: [NSLocalizedDescriptionKey: "zlib data too short"])
    }
    let cmf = data[data.startIndex]
    let flg = data[data.startIndex + 1]
    let isZlibHeader = (cmf & 0x0F) == 8 && ((UInt16(cmf) << 8 | UInt16(flg)) % 31) == 0
    var payload = data
    var expectedAdler: UInt32?
    if isZlibHeader && data.count >= 6 {
      payload = data.dropFirst(2).dropLast(4)
      expectedAdler = data.suffix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }
    let output = try rawInflate(payload)
    if let expected = expectedAdler, adler32(output) != expected {
      throw NSError(domain: errorDomain, code: 2, userInfo: [NSLocalizedDescriptionKey: "zlib adler32 mismatch"])
    }
    return output
  }

  static func adler32(_ data: Data) -> UInt32 {
    var a: UInt32 = 1
    var b: UInt32 = 0
    for byte in data {
      a = (a + UInt32(byte)) % 65521
      b = (b + a) % 65521
    }
    return (b << 16) | a
  }

  private static func rawDeflate(_ data: Data) throws -> Data {
    // 空输入的标准 raw deflate 流（final 空 stored block）
    if data.isEmpty { return Data([0x03, 0x00]) }
    let capacity = max(data.count + data.count / 100 + 128, 128)
    var destination = Data(count: capacity)
    let written = destination.withUnsafeMutableBytes { dst in
      data.withUnsafeBytes { src in
        compression_encode_buffer(
          dst.bindMemory(to: UInt8.self).baseAddress!, capacity,
          src.bindMemory(to: UInt8.self).baseAddress!, data.count,
          nil, COMPRESSION_ZLIB
        )
      }
    }
    guard written > 0 else {
      throw NSError(domain: errorDomain, code: 3, userInfo: [NSLocalizedDescriptionKey: "deflate failed"])
    }
    return destination.prefix(written)
  }

  private static func rawInflate(_ source: Data) throws -> Data {
    guard !source.isEmpty else {
      throw NSError(domain: errorDomain, code: 6, userInfo: [NSLocalizedDescriptionKey: "empty deflate stream"])
    }
    // compression_stream 字段为非可选指针，用占位指针初始化，init 会重置
    var dstDummy: UInt8 = 0
    var srcDummy: UInt8 = 0
    var stream = compression_stream(dst_ptr: &dstDummy, dst_size: 0, src_ptr: &srcDummy, src_size: 0, state: nil)
    guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
      throw NSError(domain: errorDomain, code: 4, userInfo: [NSLocalizedDescriptionKey: "inflate init failed"])
    }
    defer { compression_stream_destroy(&stream) }

    let bufferSize = 64 * 1024
    var buffer = [UInt8](repeating: 0, count: bufferSize)
    var output = Data()
    var status = COMPRESSION_STATUS_OK
    try source.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
      stream.src_ptr = src.bindMemory(to: UInt8.self).baseAddress!
      stream.src_size = source.count
      repeat {
        status = buffer.withUnsafeMutableBufferPointer { dst -> compression_status in
          stream.dst_ptr = dst.baseAddress!
          stream.dst_size = bufferSize
          return compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
        }
        if status == COMPRESSION_STATUS_ERROR {
          throw NSError(domain: errorDomain, code: 5, userInfo: [NSLocalizedDescriptionKey: "inflate failed"])
        }
        let produced = bufferSize - stream.dst_size
        if produced > 0 {
          output.append(contentsOf: buffer[0..<produced])
        }
      } while status != COMPRESSION_STATUS_END
    }
    return output
  }
}
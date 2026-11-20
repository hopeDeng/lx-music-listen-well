import Foundation

enum SyncProtocolError: Error, Equatable {
  case highServiceVersion
  case lowServiceVersion
}

struct SyncUrlInfo: Equatable {
  let wsProtocol: String
  let httpProtocol: String
  let hostPath: String
  let href: String
}

enum SyncProtocol {
  static let helloMsg = "Hello~::^-^::~v4~"
  static let idPrefix = "OjppZDo6"
  static let authMsg = "lx-music auth::"
  static let msgConnect = "lx-music connect"

  static func helloVerdict(_ text: String) throws -> Bool {
    if text == helloMsg { return true }
    if text.hasPrefix("Hello~::^-^::"),
       let serviceVersion = version(in: text),
       let localVersion = version(in: helloMsg) {
      if serviceVersion > localVersion { throw SyncProtocolError.highServiceVersion }
      if serviceVersion < localVersion { throw SyncProtocolError.lowServiceVersion }
    }
    return false
  }

  static func parseUrl(_ href: String) -> SyncUrlInfo {
    var href = href
    if href.hasSuffix("/") { href.removeLast() }
    let httpProtocol = href.hasPrefix("https:") ? "https:" : "http:"
    return SyncUrlInfo(
      wsProtocol: httpProtocol == "https:" ? "wss:" : "ws:",
      httpProtocol: httpProtocol,
      hostPath: href.replacingOccurrences(of: httpProtocol + "//", with: ""),
      href: href
    )
  }

  static func backoffMs(failedNum: Int) -> Int {
    min(2000 + (failedNum / 2) * 3000, 30000)
  }

  private static func version(in text: String) -> Int? {
    guard let range = text.range(of: #"v(\d+)"#, options: .regularExpression) else { return nil }
    return Int(text[range].dropFirst())
  }
}

enum SyncFrame {
  static func encode(_ message: String) throws -> String {
    // JS msg.length 按 UTF-16 单元计数，阈值保持一致以互通
    guard message.utf16.count > 1024 else { return message }
    let compressed = try LxGzip.compress(Data(message.utf8))
    return "cg_" + compressed.base64EncodedString()
  }

  static func decode(_ frame: String) throws -> String {
    guard frame.hasPrefix("cg_") else { return frame }
    guard let data = CryptoPrimitives.base64Decode(String(frame.dropFirst(3))),
          let text = String(data: try LxGzip.decompress(data), encoding: .utf8) else {
      throw LxGzipError.invalidData
    }
    return text
  }
}
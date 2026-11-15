import CryptoKit
import Foundation

enum CryptoPrimitives {
  static func base64Encode(_ string: String) -> String {
    base64Encode(Data(string.utf8))
  }

  static func base64Encode(_ data: Data) -> String {
    data.base64EncodedString()
  }

  static func base64Decode(_ string: String) -> Data? {
    Data(base64Encoded: string, options: .ignoreUnknownCharacters)
  }

  static func md5Hex(urlEncoded string: String) -> String {
    let percentDecoded = string.removingPercentEncoding ?? string
    let decoded = percentDecoded.replacingOccurrences(of: "+", with: " ")
    let digest = Insecure.MD5.hash(data: Data(decoded.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  static func md5Hex(_ string: String) -> String {
    let digest = Insecure.MD5.hash(data: Data(string.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  static func sha1Hex(_ string: String) -> String {
    let digest = Insecure.SHA1.hash(data: Data(string.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  /// 对齐 Android 的 `b642buf`：Base64 解码后按有符号 Int8 输出 JSON 数组。
  static func signedByteArrayJSON(base64 string: String) -> String {
    guard let data = base64Decode(string) else { return "" }
    let values = data.map { String(Int8(bitPattern: $0)) }
    return "[" + values.joined(separator: ",") + "]"
  }
}

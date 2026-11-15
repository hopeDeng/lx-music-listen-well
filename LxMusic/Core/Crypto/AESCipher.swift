import CommonCrypto
import Foundation

enum AESCipher {
  enum Mode {
    case cbcPKCS7
    case ecbNoPadding
  }

  static func encrypt(dataB64: String, keyB64: String, ivB64: String, modeString: String) -> String {
    guard let data = CryptoPrimitives.base64Decode(dataB64),
          let key = CryptoPrimitives.base64Decode(keyB64) else {
      return ""
    }
    let iv = ivB64.isEmpty ? Data() : (CryptoPrimitives.base64Decode(ivB64) ?? Data())
    let mode: Mode = iv.isEmpty ? .ecbNoPadding : .cbcPKCS7
    return encrypt(data: data, key: key, iv: iv, mode: mode)?.base64EncodedString() ?? ""
  }

  static func encrypt(data: Data, key: Data, iv: Data, mode: Mode) -> Data? {
    var ivBytes = [UInt8](repeating: 0, count: 16)
    if mode == .cbcPKCS7 {
      let prefix = [UInt8](iv.prefix(16))
      for (index, byte) in prefix.enumerated() {
        ivBytes[index] = byte
      }
    }

    let options = mode == .cbcPKCS7 ? CCOptions(kCCOptionPKCS7Padding) : 0
    var output = [UInt8](repeating: 0, count: data.count + kCCBlockSizeAES128)
    var outputLength = 0
    let status = CCCrypt(
      CCOperation(kCCEncrypt),
      CCAlgorithm(kCCAlgorithmAES),
      options,
      [UInt8](key), key.count,
      mode == .cbcPKCS7 ? ivBytes : nil,
      [UInt8](data), data.count,
      &output, output.count,
      &outputLength
    )
    guard status == kCCSuccess else { return nil }
    return Data(output.prefix(outputLength))
  }
}

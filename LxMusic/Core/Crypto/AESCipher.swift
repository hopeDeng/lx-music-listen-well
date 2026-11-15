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

    let options: CCOptions = mode == .cbcPKCS7
      ? CCOptions(kCCOptionPKCS7Padding)
      : CCOptions(kCCOptionECBMode)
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

  static func decrypt(dataB64: String, keyB64: String, ivB64: String, modeString: String) -> String? {
    guard let encrypted = CryptoPrimitives.base64Decode(dataB64), !encrypted.isEmpty,
          let key = CryptoPrimitives.base64Decode(keyB64), !key.isEmpty else {
      return nil
    }
    let iv = ivB64.isEmpty ? Data() : (CryptoPrimitives.base64Decode(ivB64) ?? Data())
    let mode: Mode = iv.isEmpty ? .ecbNoPadding : .cbcPKCS7
    guard let plain = decrypt(data: encrypted, key: key, iv: iv, mode: mode) else { return nil }
    return String(data: plain, encoding: .utf8)
  }

  static func decrypt(data: Data, key: Data, iv: Data, mode: Mode) -> Data? {
    var ivBytes = [UInt8](repeating: 0, count: 16)
    if mode == .cbcPKCS7 {
      let prefix = [UInt8](iv.prefix(16))
      for (index, byte) in prefix.enumerated() {
        ivBytes[index] = byte
      }
    }

    let options: CCOptions = mode == .cbcPKCS7
      ? CCOptions(kCCOptionPKCS7Padding)
      : CCOptions(kCCOptionECBMode)
    var output = [UInt8](repeating: 0, count: data.count + kCCBlockSizeAES128)
    var outputLength = 0
    let status = CCCrypt(
      CCOperation(kCCDecrypt),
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

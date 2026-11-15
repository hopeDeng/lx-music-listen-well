import Foundation
import Security

enum RSACipher {
  static func encrypt(dataB64: String, publicKeyBase64DER: String, padding: String) -> String {
    guard let data = CryptoPrimitives.base64Decode(dataB64),
          let spki = CryptoPrimitives.base64Decode(publicKeyBase64DER),
          let pkcs1 = pkcs1PublicKey(fromSPKI: spki),
          let key = SecKeyCreateWithData(
            pkcs1 as CFData,
            [
              kSecAttrKeyType: kSecAttrKeyTypeRSA,
              kSecAttrKeyClass: kSecAttrKeyClassPublic,
            ] as CFDictionary,
            nil
          ) else {
      return ""
    }

    let algorithm: SecKeyAlgorithm = padding.contains("OAEPWithSHA1AndMGF1Padding")
      ? .rsaEncryptionOAEPSHA1
      : .rsaEncryptionRaw
    guard SecKeyIsAlgorithmSupported(key, .encrypt, algorithm),
          let encrypted = SecKeyCreateEncryptedData(key, algorithm, data as CFData, nil) else {
      return ""
    }
    return (encrypted as Data).base64EncodedString()
  }

  /// 从 SubjectPublicKeyInfo（X.509）中提取 PKCS#1 RSAPublicKey。
  static func pkcs1PublicKey(fromSPKI spki: Data) -> Data? {
    guard let tagRange = spki.range(of: Data([0x03])), tagRange.lowerBound > 0 else { return nil }
    var index = tagRange.upperBound
    guard index < spki.count else { return nil }
    var length = Int(spki[index])
    index += 1
    if length & 0x80 != 0 {
      let byteCount = length & 0x7f
      guard byteCount > 0, index + byteCount <= spki.count else { return nil }
      length = 0
      for offset in 0..<byteCount {
        length = (length << 8) | Int(spki[index + offset])
      }
      index += byteCount
    }
    guard length > 1, index + length <= spki.count else { return nil }
    let start = index + 1
    return spki.subdata(in: start..<(start + length - 1))
  }

  /// 把 PKCS#1 RSAPublicKey 包装成 SubjectPublicKeyInfo。
  static func spki(fromPKCS1 pkcs1: Data) -> Data {
    let algorithm = Data([
      0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86,
      0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00,
    ])
    let bitString = Data([0x00]) + pkcs1
    let bitStringContent = Data([0x03]) + derLength(bitString.count) + bitString
    let content = algorithm + bitStringContent
    return Data([0x30]) + derLength(content.count) + content
  }

  private static func derLength(_ length: Int) -> Data {
    if length < 0x80 { return Data([UInt8(length)]) }
    var value = length
    var bytes: [UInt8] = []
    while value > 0 {
      bytes.insert(UInt8(value & 0xff), at: 0)
      value >>= 8
    }
    return Data([0x80 | UInt8(bytes.count)] + bytes)
  }
}

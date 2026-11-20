import Foundation
import Security

enum SyncCryptoError: Error, Equatable {
  case keyGenerationFailed
}

enum SyncCrypto {
  static func md5Hex(_ string: String) -> String {
    CryptoPrimitives.md5Hex(string)
  }

  static func deriveKey(authCode: String) -> String {
    let prefix = String(md5Hex(authCode).prefix(16))
    return Data(prefix.utf8).base64EncodedString()
  }

  static func aesEncrypt(_ text: String, key: String) -> String? {
    guard let keyData = CryptoPrimitives.base64Decode(key) else { return nil }
    let plain = Data(CryptoPrimitives.base64Encode(text).utf8)
    return AESCipher.encrypt(data: plain, key: keyData, iv: Data(), mode: .ecbPKCS7)?.base64EncodedString()
  }

  static func aesDecrypt(_ encryptedB64: String, key: String) -> String? {
    guard let cipher = CryptoPrimitives.base64Decode(encryptedB64),
          let keyData = CryptoPrimitives.base64Decode(key),
          let plain = AESCipher.decrypt(data: cipher, key: keyData, iv: Data(), mode: .ecbPKCS7),
          let b64Text = String(data: plain, encoding: .utf8),
          let textData = CryptoPrimitives.base64Decode(b64Text) else { return nil }
    return String(data: textData, encoding: .utf8)
  }

  static func rsaEncrypt(_ data: Data, publicKeyPEM: String) -> String? {
    guard let spki = pemBody(publicKeyPEM, label: "PUBLIC KEY"),
          let pkcs1 = RSACipher.pkcs1PublicKey(fromSPKI: spki),
          let key = SecKeyCreateWithData(
            pkcs1 as CFData,
            [
              kSecAttrKeyType: kSecAttrKeyTypeRSA,
              kSecAttrKeyClass: kSecAttrKeyClassPublic,
            ] as CFDictionary,
            nil
          ),
          let encrypted = SecKeyCreateEncryptedData(key, .rsaEncryptionOAEPSHA1, data as CFData, nil) else {
      return nil
    }
    return (encrypted as Data).base64EncodedString()
  }

  static func rsaDecrypt(_ ciphertextB64: String, privateKeyPEM: String) -> String? {
    guard let cipher = CryptoPrimitives.base64Decode(ciphertextB64),
          let pkcs8 = pemBody(privateKeyPEM, label: "PRIVATE KEY"),
          let pkcs1 = pkcs1PrivateKey(fromPKCS8: pkcs8),
          let key = SecKeyCreateWithData(
            pkcs1 as CFData,
            [
              kSecAttrKeyType: kSecAttrKeyTypeRSA,
              kSecAttrKeyClass: kSecAttrKeyClassPrivate,
            ] as CFDictionary,
            nil
          ),
          let decrypted = SecKeyCreateDecryptedData(key, .rsaEncryptionOAEPSHA1, cipher as CFData, nil) else {
      return nil
    }
    return String(data: decrypted as Data, encoding: .utf8)
  }

  static func generateKeyPair() throws -> (publicKey: String, privateKey: String) {
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
      kSecAttrKeySizeInBits as String: 2048,
    ]
    var error: Unmanaged<CFError>?
    guard let privateKey = SecKeyCreateRandomKey(attributes as CFDictionary, &error),
          let publicKey = SecKeyCopyPublicKey(privateKey),
          let publicPKCS1 = SecKeyCopyExternalRepresentation(publicKey, &error) as Data?,
          let privatePKCS1 = SecKeyCopyExternalRepresentation(privateKey, &error) as Data? else {
      throw SyncCryptoError.keyGenerationFailed
    }
    // SecKey 导出为 PKCS1，桌面端/node 期望 SPKI 公钥与 PKCS8 私钥 PEM
    let spki = RSACipher.spki(fromPKCS1: publicPKCS1)
    let pkcs8 = pkcs8PrivateKey(fromPKCS1: privatePKCS1)
    return (
      "-----BEGIN PUBLIC KEY-----" + spki.base64EncodedString() + "-----END PUBLIC KEY-----",
      "-----BEGIN PRIVATE KEY-----" + pkcs8.base64EncodedString() + "-----END PRIVATE KEY-----"
    )
  }

  // MARK: - PEM / DER helpers

  private static func pemBody(_ pem: String, label: String) -> Data? {
    let stripped = pem
      .replacingOccurrences(of: "-----BEGIN \(label)-----", with: "")
      .replacingOccurrences(of: "-----END \(label)-----", with: "")
      .components(separatedBy: .whitespacesAndNewlines)
      .joined()
    return CryptoPrimitives.base64Decode(stripped)
  }

  private static func pkcs1PrivateKey(fromPKCS8 data: Data) -> Data? {
    let bytes = [UInt8](data)
    var index = 0
    func element() -> (content: Range<Int>, next: Int)? {
      guard index + 2 <= bytes.count else { return nil }
      index += 1
      var length = Int(bytes[index])
      index += 1
      if length & 0x80 != 0 {
        let count = length & 0x7f
        guard count > 0, index + count <= bytes.count else { return nil }
        length = 0
        for offset in 0..<count {
          length = (length << 8) | Int(bytes[index + offset])
        }
        index += count
      }
      guard index + length <= bytes.count else { return nil }
      let content = index..<(index + length)
      return (content, index + length)
    }
    // PrivateKeyInfo ::= SEQUENCE { version INTEGER, algorithm SEQUENCE, privateKey OCTET STRING }
    guard bytes.first == 0x30, let outer = element() else { return nil }
    index = outer.content.lowerBound
    guard bytes[index] == 0x02, let version = element() else { return nil }
    index = version.next
    guard bytes[index] == 0x30, let algorithm = element() else { return nil }
    index = algorithm.next
    guard bytes[index] == 0x04, let octet = element() else { return nil }
    return data.subdata(in: octet.content)
  }

  private static func pkcs8PrivateKey(fromPKCS1 pkcs1: Data) -> Data {
    let version = Data([0x02, 0x01, 0x00])
    let algorithm = Data([
      0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86,
      0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00,
    ])
    let octet = Data([0x04]) + derLength(pkcs1.count) + pkcs1
    let content = version + algorithm + octet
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
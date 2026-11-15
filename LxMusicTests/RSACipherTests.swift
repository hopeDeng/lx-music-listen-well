import Security
import XCTest
@testable import LxMusic

final class RSACipherTests: XCTestCase {
  func testNoPaddingEncryptRoundTrip() throws {
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
      kSecAttrKeySizeInBits as String: 2048,
    ]
    var error: Unmanaged<CFError>?
    let privateKey = try XCTUnwrap(SecKeyCreateRandomKey(attributes as CFDictionary, &error))
    let publicKey = try XCTUnwrap(SecKeyCopyPublicKey(privateKey))
    let pkcs1 = try XCTUnwrap(SecKeyCopyExternalRepresentation(publicKey, &error) as Data?)
    let spki = RSACipher.spki(fromPKCS1: pkcs1)

    var plaintext = Data(count: 256)
    for index in 0..<plaintext.count {
      plaintext[index] = UInt8(index % 256)
    }

    let encryptedB64 = RSACipher.encrypt(
      dataB64: plaintext.base64EncodedString(),
      publicKeyBase64DER: spki.base64EncodedString(),
      padding: "RSA/ECB/NoPadding"
    )
    let encrypted = try XCTUnwrap(Data(base64Encoded: encryptedB64))
    let decrypted = try XCTUnwrap(
      SecKeyCreateDecryptedData(privateKey, .rsaEncryptionRaw, encrypted as CFData, &error) as Data?
    )
    XCTAssertEqual(decrypted, plaintext)
  }

  func testInvalidKeyReturnsEmptyString() {
    XCTAssertEqual(
      RSACipher.encrypt(dataB64: "aGVsbG8=", publicKeyBase64DER: "aGVsbG8=", padding: "RSA/ECB/NoPadding"),
      ""
    )
  }
}

import XCTest
@testable import LxMusic

final class CryptoOnlineTests: XCTestCase {
  private let keyB64 = CryptoPrimitives.base64Encode("0123456789abcdef")
  private let ivB64 = "AAECAwQFBgcICQoLDA0ODw=="

  func testMD5HexUsesRawUTF8() {
    XCTAssertEqual(CryptoPrimitives.md5Hex("hello"), "5d41402abc4b2a76b9719d911017c592")
    XCTAssertEqual(CryptoPrimitives.md5Hex("a+b"), "65c884f742c8591808a121a828bc09f8")
  }

  func testSHA1Hex() {
    XCTAssertEqual(CryptoPrimitives.sha1Hex("hello"), "aaf4c61ddcc5e8a2dabede0f3b482cd9aea9434d")
  }

  func testAESDecryptECBNoPadding() {
    let encrypted = AESCipher.encrypt(
      dataB64: CryptoPrimitives.base64Encode("abcdefghijklmnop"),
      keyB64: keyB64,
      ivB64: "",
      modeString: "AES"
    )
    XCTAssertEqual(encrypted, "hWJ98EUed0DrJgsd8fT8ZA==")
    XCTAssertEqual(
      AESCipher.decrypt(dataB64: encrypted, keyB64: keyB64, ivB64: "", modeString: "AES"),
      "abcdefghijklmnop"
    )
  }

  func testAESECBHandlesMultipleBlocks() {
    let plain = "abcdefghijklmnopabcdefghijklmnop"
    let encrypted = AESCipher.encrypt(
      dataB64: CryptoPrimitives.base64Encode(plain),
      keyB64: keyB64,
      ivB64: "",
      modeString: "AES"
    )
    XCTAssertEqual(encrypted, "hWJ98EUed0DrJgsd8fT8ZIViffBFHndA6yYLHfH0/GQ=")
    XCTAssertEqual(
      AESCipher.decrypt(dataB64: encrypted, keyB64: keyB64, ivB64: "", modeString: "AES"),
      plain
    )
  }

  func testAESDecryptCBCPKCS7() {
    let encrypted = AESCipher.encrypt(
      dataB64: CryptoPrimitives.base64Encode("hello world"),
      keyB64: keyB64,
      ivB64: ivB64,
      modeString: "AES/CBC/PKCS7Padding"
    )
    XCTAssertEqual(encrypted, "OQaYvr78d5eogNH32Thzqw==")
    XCTAssertEqual(
      AESCipher.decrypt(
        dataB64: encrypted,
        keyB64: keyB64,
        ivB64: ivB64,
        modeString: "AES/CBC/PKCS7Padding"
      ),
      "hello world"
    )
  }

  func testAESDecryptRejectsInvalidInput() {
    XCTAssertNil(AESCipher.decrypt(dataB64: "%%%", keyB64: keyB64, ivB64: "", modeString: "AES"))
    XCTAssertNil(AESCipher.decrypt(dataB64: "AAAA", keyB64: keyB64, ivB64: "", modeString: "AES"))
  }
}

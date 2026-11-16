import XCTest
@testable import LxMusic

final class AESCipherTests: XCTestCase {
  private let keyB64 = CryptoPrimitives.base64Encode("0123456789abcdef")

  func testECBNoPaddingMatchesOpenSSL() {
    let dataB64 = CryptoPrimitives.base64Encode("abcdefghijklmnop")
    let result = AESCipher.encrypt(
      dataB64: dataB64,
      keyB64: keyB64,
      ivB64: "",
      modeString: "AES"
    )
    XCTAssertEqual(result, "hWJ98EUed0DrJgsd8fT8ZA==")
  }

  func testCBCPKCS7MatchesOpenSSL() {
    let dataB64 = CryptoPrimitives.base64Encode("hello world")
    let ivB64 = CryptoPrimitives.base64Encode(Data([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]))
    let result = AESCipher.encrypt(
      dataB64: dataB64,
      keyB64: keyB64,
      ivB64: ivB64,
      modeString: "AES/CBC/PKCS7Padding"
    )
    XCTAssertEqual(result, "OQaYvr78d5eogNH32Thzqw==")
  }

  func testECBPKCS7MatchesOpenSSL() {
    let dataB64 = CryptoPrimitives.base64Encode("hello world")
    let result = AESCipher.encrypt(
      dataB64: dataB64,
      keyB64: keyB64,
      ivB64: "",
      modeString: "AES/ECB/PKCS7Padding"
    )
    XCTAssertEqual(result, "gWm+1O9JqIdFWcWyANqt5w==")
  }

  func testEmptyIVSelectsECB() {
    let dataB64 = CryptoPrimitives.base64Encode("abcdefghijklmnop")
    XCTAssertEqual(
      AESCipher.encrypt(dataB64: dataB64, keyB64: keyB64, ivB64: "", modeString: "AES/CBC/PKCS7Padding"),
      AESCipher.encrypt(dataB64: dataB64, keyB64: keyB64, ivB64: "", modeString: "AES")
    )
  }
}

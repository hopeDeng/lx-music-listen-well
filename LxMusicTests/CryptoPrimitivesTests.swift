import XCTest
@testable import LxMusic

final class CryptoPrimitivesTests: XCTestCase {
  func testBase64Encode() {
    XCTAssertEqual(CryptoPrimitives.base64Encode("hello"), "aGVsbG8=")
  }

  func testBase64Decode() {
    XCTAssertEqual(CryptoPrimitives.base64Decode("aGVsbG8="), Data("hello".utf8))
  }

  func testMD5DecodesURLEncodedInput() {
    XCTAssertEqual(CryptoPrimitives.md5Hex(urlEncoded: "hello"), "5d41402abc4b2a76b9719d911017c592")
  }

  func testMD5TreatsPlusAsSpace() {
    XCTAssertEqual(
      CryptoPrimitives.md5Hex(urlEncoded: "a+b"),
      CryptoPrimitives.md5Hex(urlEncoded: "a%20b")
    )
  }

  func testSignedByteArrayUsesSignedValues() {
    XCTAssertEqual(CryptoPrimitives.signedByteArrayJSON(base64: "/wCA"), "[-1,0,-128]")
  }
}

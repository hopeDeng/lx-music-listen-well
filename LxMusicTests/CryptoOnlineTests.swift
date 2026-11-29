import XCTest
@testable import LxMusic

final class CryptoOnlineTests: XCTestCase {
  private let keyB64 = CryptoPrimitives.base64Encode("0123456789abcdef")
  private let ivB64 = "AAECAwQFBgcICQoLDA0ODw=="

  private func fileSource(_ relative: String) -> String {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
    return (try? String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)) ?? ""
  }

  func testNetEasePlaylistDetailUsesWeapiForwardEndpoint() {
    let bundled = fileSource("LxMusic/Resources/music-sdk.js")
    let vendor = fileSource("Vendor/music-sdk/src/utils/musicSdk/wy/songList.js")
    let sync = fileSource("Tools/music-sdk/sync.sh")

    XCTAssertFalse(vendor.contains("https://music.163.com/api/linux/forward"),
                   "网易云歌单详情不应再请求已返回 502 的 linux/forward")
    XCTAssertTrue(vendor.contains("https://music.163.com/weapi/v3/playlist/detail"),
                  "网易云歌单详情应改用 weapi 详情接口")
    XCTAssertTrue(vendor.contains("form: weapi({"),
                  "网易云歌单详情应使用 weapi 签名参数")
    XCTAssertFalse(bundled.contains("https://music.163.com/api/linux/forward"),
                   "内置 music-sdk 不应再包含失效的 linux/forward 请求")
    XCTAssertTrue(bundled.contains("https://music.163.com/weapi/v3/playlist/detail"),
                  "内置 music-sdk 应包含 weapi 详情接口")
    XCTAssertTrue(sync.contains("/api/linux/forward"),
                  "同步脚本需包含旧接口替换目标")
    XCTAssertTrue(sync.contains("/weapi/v3/playlist/detail"),
                  "同步脚本需包含新接口替换结果")
  }

  func testNetEaseWeAPIPlaylistDetailUsesPKCS7Padding() {
    let bundled = fileSource("LxMusic/Resources/music-sdk.js")
    let vendor = fileSource("Vendor/music-sdk/src/utils/musicSdk/wy/utils/crypto.js")
    let sync = fileSource("Tools/music-sdk/sync.sh")

    XCTAssertFalse(bundled.contains("AES_MODE.ECB_128_PKCS7Padding, linuxapiKey"),
                   "内置 music-sdk 不应再保留 linuxapi PKCS7 路径")
    XCTAssertTrue(bundled.contains("AES_MODE.CBC_128_PKCS7Padding, presetKey, iv"),
                  "内置 music-sdk 的 weapi 应使用 CBC PKCS7")
    XCTAssertTrue(bundled.contains("AES_MODE.ECB_128_PKCS7Padding, eapiKey"),
                  "内置 music-sdk 的 eapi 应使用 ECB PKCS7")
    XCTAssertFalse(vendor.contains("AES_MODE.ECB_128_NoPadding, linuxapiKey"),
                   "同步源码的 linuxapi 不应使用 NoPadding")
    XCTAssertTrue(vendor.contains("AES_MODE.ECB_128_PKCS7Padding, linuxapiKey"),
                  "同步源码的 linuxapi 应使用 PKCS7")
    XCTAssertTrue(sync.contains("AES_MODE.ECB_128_PKCS7Padding, linuxapiKey"),
                  "同步脚本应包含 linuxapi PKCS7 补丁")
  }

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

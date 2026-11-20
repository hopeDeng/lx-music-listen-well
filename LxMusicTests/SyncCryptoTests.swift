import Foundation
import XCTest
@testable import LxMusic

final class SyncCryptoTests: XCTestCase {
  private let fixtureKey = "ZTEwYWRjMzk0OWJhNTlhYg=="
  private let fixtureAuthText = "lx-music auth::\nTESTPUBLICKEY\niPhone\nlx_music_mobile"
  private let fixtureAuthEnc = "+axrvFwfOAYmiRqHyG+ocLtG80daWupZXwsAFXkdh3ME4J97YmBmY3zMTcFh7dharKRziYQulDdalxVWjM/qrQ+/VxD4Cpr6HkRWLm5zC60="
  private let fixtureHelloEnc = "JDVwX/HD4niG7NGuHXQyTsWyxRmBIRaWxoOZvlFc/+o="
  private let fixturePubPEM = "-----BEGIN PUBLIC KEY-----MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAp8ugWrFwNDCO09XSf26H6QOZC0kE1WLbmIxkpXF0B70nYzcYeY47IGPFtyMnQ2/oBvr/qHlnTS7TVF9rXPTR2YqFt3h+DveRjab6t2IOVft1yA/DVRzoh194DQHhnGYv2KJ4Cxj6C6aJwPg+OXQPZBUlfZRZvwyDDRDp2Q/UCyYOO27vHsRo/1pc47+ujmCIKvu7X1a1CmM2mgVNXESYX34+yWoHZDjs3UktvKk7BJHBCmOB2Tkp8z7QgdkjNH1cVGm5z1qN1euF8phyn5djI3kWLhEanONg/zwbousBGyqoqIOU6X6iJi2PYO7+9l4VpqdFt9L7DRaFZUcm8UZJiwIDAQAB-----END PUBLIC KEY-----"
  private let fixturePrivPEM = "-----BEGIN PRIVATE KEY-----MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQCny6BasXA0MI7T1dJ/bofpA5kLSQTVYtuYjGSlcXQHvSdjNxh5jjsgY8W3IydDb+gG+v+oeWdNLtNUX2tc9NHZioW3eH4O95GNpvq3Yg5V+3XID8NVHOiHX3gNAeGcZi/YongLGPoLponA+D45dA9kFSV9lFm/DIMNEOnZD9QLJg47bu8exGj/Wlzjv66OYIgq+7tfVrUKYzaaBU1cRJhffj7JagdkOOzdSS28qTsEkcEKY4HZOSnzPtCB2SM0fVxUabnPWo3V64XymHKfl2MjeRYuERqc42D/PBui6wEbKqiog5TpfqImLY9g7v72XhWmp0W30vsNFoVlRybxRkmLAgMBAAECggEAG919ikIoS4p61aQPOnldGa2ux0h/hH5P0IQUHMN8DOL1PQ1Dw8ACgqz/AxxT42ecpTgep9hNduxdTQgxmLTReqp97UuVx5+GbPs7bKPclJvXYft4KVTNKtoIYkSbNnFj5bqJa/JgZ/nmq4SuNLVY7vpyCOpPgyItS0ixRQpTYOxSKX3pHEkYHVbZJb26HKJc++iLwM+m/bbYvpA2WUamHKjUPLZ6nLbaAlUQB0q+PiesX/1+GHQIalJzVMYqAP70IFgq6/qPQCiJj6d6TbdxjmHvKsLyrmb/OG5eELPCUBwE2NU4HVTiQEMXcgz9OesYMXBiweNLe0YdTA4PR+plUQKBgQDootKt6NHKGdQ7+DOK1cG5euS6bvy2tyzaNe/pzPFQDxAQRB/ZRUxB6MzVV1pEnDG3HiWbcfDewrcdhvsEWaE/5/NooXKGdezcvZy8FyudXNvluJvQQKMlz7aPqRI6RR2R4TSsy7Y9wZiklXxUipRJfI7BBG67D8MJu58w/f+98QKBgQC4pbja2c7Pn6c2XrOZ09744TDlvT2kfItGlpwHrw5sxw1tUrBvCVsV+Z+hn2ao8+Kbmf0wfJ0a1QJ9x68qFTTtOFe1fBrsuDfrc6UAL93//xoZ04HvT5GFEca20cIH3Yj3wbhhQK1vJpTyk7zq640n1AoMPStpmRvpOTaZ3+azOwKBgCtn1e9k9V/EGflmghdxcsfsyiiO9NAStWexkKYK+yt45AJk85xSdbwGd9GGju0mR5BnK5UpWUv3ALudp9BT+OY3nQ70sK2t6xf0uP3PRPADl3PxUgE1TjuL2gBMB36fzridUHq9N6+mI5jx21Ta1ngvqWMSNKbqdfWm8Djv63vBAoGAEoh/v2exPGG39NsYh84eSTjBIa4W69WcXR9s1dCaUAzCqkBseRilTdVaUmyfb0HbcubH5P/8/N54e4t5Z23tfAn1s7+bLDtpUXawDw6+550BT6pNFmoUHxkjquHu6b8wqj2Fdi15uvhSZu6xPZsa9e5we74AB39Yr9YQRu2USFUCgYEAgMSCcpnQ4/StEWnAC72xrnrjaKHk9umooeG62saqTHs9En3utR9/AhZXT89K34BowqhWButUknPlv3SLj1kORl31dJa/hPsGbosWGbdN04ut1FDelC0zqKmvIo9lZwzCSQVEkXGNXfD/OcVNCQBWdj0DKUNUlnVwxvEEjmbeVrc=-----END PRIVATE KEY-----"
  private let fixtureRsaEnc = "iZ/NOZpemgsd4vEEAGPuvQH77pPLTDb4P703zp2S53VtxAncbzYOHthFNVj4/X3CEZTq9b+yMVmmxsiPeoIak4nRtwqRT8/V35hEicScqKyW3/l0VF1SXucmWEbEDIePIS9vm23lLSII0aKDQ36qvmrF857IplyXLus4EJ7SnxTY0G6hzhMazHhAPvNCFdJPJMpGMu9SXj5pC0iYcRkMd7UclMzsyLlr/vHOc11E6tDuDS64DbQVStxTPn2Mq6qiZ56P7Rlamezj0Ll7DrF7lXA3rWEDqeMbxadN7R5v8bSVh7EWcwLdrOf6B04rscp9P177E4NfXYuJToL43B55ww=="

  // MARK: - MD5 / key derivation

  func testMd5Hex() {
    XCTAssertEqual(SyncCrypto.md5Hex("123456"), "e10adc3949ba59abbe56e057f20f883e")
  }

  func testDeriveKey() {
    XCTAssertEqual(SyncCrypto.deriveKey(authCode: "123456"), fixtureKey)
  }

  // MARK: - AES fixtures

  func testAesEncryptAuthMessageMatchesNodeFixture() throws {
    let enc = try XCTUnwrap(SyncCrypto.aesEncrypt(fixtureAuthText, key: fixtureKey))
    XCTAssertEqual(enc, fixtureAuthEnc)
  }

  func testAesEncryptHelloMatchesNodeFixture() throws {
    let enc = try XCTUnwrap(SyncCrypto.aesEncrypt(SyncProtocol.helloMsg, key: fixtureKey))
    XCTAssertEqual(enc, fixtureHelloEnc)
  }

  func testAesDecryptAuthFixture() throws {
    let text = try XCTUnwrap(SyncCrypto.aesDecrypt(fixtureAuthEnc, key: fixtureKey))
    XCTAssertEqual(text, fixtureAuthText)
  }

  func testAesDecryptHelloFixture() throws {
    let text = try XCTUnwrap(SyncCrypto.aesDecrypt(fixtureHelloEnc, key: fixtureKey))
    XCTAssertEqual(text, SyncProtocol.helloMsg)
  }

  // MARK: - RSA fixtures

  func testRsaDecryptNodeCiphertextWithFixedPrivateKey() throws {
    let text = try XCTUnwrap(SyncCrypto.rsaDecrypt(fixtureRsaEnc, privateKeyPEM: fixturePrivPEM))
    XCTAssertEqual(text, SyncProtocol.helloMsg)
  }

  func testRsaEncryptWithFixedPublicKeyDecryptsWithFixedPrivateKey() throws {
    let enc = try XCTUnwrap(SyncCrypto.rsaEncrypt(Data(SyncProtocol.helloMsg.utf8), publicKeyPEM: fixturePubPEM))
    let text = try XCTUnwrap(SyncCrypto.rsaDecrypt(enc, privateKeyPEM: fixturePrivPEM))
    XCTAssertEqual(text, SyncProtocol.helloMsg)
  }

  func testGenerateKeyPairPEMHeaders() throws {
    let pair = try SyncCrypto.generateKeyPair()
    XCTAssertTrue(pair.publicKey.contains("-----BEGIN PUBLIC KEY-----"))
    XCTAssertTrue(pair.publicKey.contains("-----END PUBLIC KEY-----"))
    XCTAssertTrue(pair.privateKey.contains("-----BEGIN PRIVATE KEY-----"))
    XCTAssertTrue(pair.privateKey.contains("-----END PRIVATE KEY-----"))
  }

  func testRsaRoundTripWithGeneratedKeyPair() throws {
    let pair = try SyncCrypto.generateKeyPair()
    let message = "lx-music roundtrip 中文 🎵"
    let enc = try XCTUnwrap(SyncCrypto.rsaEncrypt(Data(message.utf8), publicKeyPEM: pair.publicKey))
    let text = try XCTUnwrap(SyncCrypto.rsaDecrypt(enc, privateKeyPEM: pair.privateKey))
    XCTAssertEqual(text, message)
  }

  // MARK: - Frame encode/decode

  func testFrameEncodeShortUnchanged() throws {
    XCTAssertEqual(try SyncFrame.encode("hello"), "hello")
    XCTAssertEqual(try SyncFrame.encode(String(repeating: "a", count: 1024)), String(repeating: "a", count: 1024))
  }

  func testFrameEncodeLongCompressesAndRoundTrips() throws {
    let long = String(repeating: "lx-music sync payload ", count: 100)
    let frame = try SyncFrame.encode(long)
    XCTAssertTrue(frame.hasPrefix("cg_"))
    XCTAssertLessThan(frame.count, long.count)
    XCTAssertEqual(try SyncFrame.decode(frame), long)
  }

  func testFrameDecodePlainUnchanged() throws {
    XCTAssertEqual(try SyncFrame.decode("plain message"), "plain message")
  }

  // MARK: - parseUrl

  func testParseUrlHttpsTrailingSlash() {
    let info = SyncProtocol.parseUrl("https://h:9527/")
    XCTAssertEqual(info.wsProtocol, "wss:")
    XCTAssertEqual(info.httpProtocol, "https:")
    XCTAssertEqual(info.hostPath, "h:9527")
    XCTAssertEqual(info.href, "https://h:9527")
  }

  func testParseUrlHttp() {
    let info = SyncProtocol.parseUrl("http://127.0.0.1:9527")
    XCTAssertEqual(info.wsProtocol, "ws:")
    XCTAssertEqual(info.httpProtocol, "http:")
    XCTAssertEqual(info.hostPath, "127.0.0.1:9527")
  }

  // MARK: - hello verdict

  func testHelloVerdictOk() throws {
    XCTAssertTrue(try SyncProtocol.helloVerdict(SyncProtocol.helloMsg))
  }

  func testHelloVerdictHighVersionThrows() {
    XCTAssertThrowsError(try SyncProtocol.helloVerdict("Hello~::^-^::~v5~")) { error in
      XCTAssertEqual(error as? SyncProtocolError, .highServiceVersion)
    }
  }

  func testHelloVerdictLowVersionThrows() {
    XCTAssertThrowsError(try SyncProtocol.helloVerdict("Hello~::^-^::~v3~")) { error in
      XCTAssertEqual(error as? SyncProtocolError, .lowServiceVersion)
    }
  }

  func testHelloVerdictGarbageReturnsFalse() throws {
    XCTAssertFalse(try SyncProtocol.helloVerdict("garbage"))
    XCTAssertFalse(try SyncProtocol.helloVerdict(""))
  }

  // MARK: - backoff

  func testBackoff() {
    XCTAssertEqual(SyncProtocol.backoffMs(failedNum: 0), 2000)
    XCTAssertEqual(SyncProtocol.backoffMs(failedNum: 4), 8000)
    XCTAssertEqual(SyncProtocol.backoffMs(failedNum: 20), 30000)
  }
}
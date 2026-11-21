import Foundation
import XCTest
@testable import LxMusic

final class FakeWSConnection: WSConnection {
  private(set) var sent: [String] = []
  private var buffer: [String] = []
  private var closedCode: Int?
  private var continuation: CheckedContinuation<String, Error>?

  func send(_ text: String) async throws {
    sent.append(text)
  }

  func receive() async throws -> String {
    if !buffer.isEmpty { return buffer.removeFirst() }
    if let code = closedCode { throw SyncTransportError.closed(code: code) }
    return try await withCheckedThrowingContinuation { continuation = $0 }
  }

  func close(code: Int) {
    simulateClose(code: code)
  }

  func push(_ text: String) {
    if let continuation {
      self.continuation = nil
      continuation.resume(returning: text)
    } else {
      buffer.append(text)
    }
  }

  func simulateClose(code: Int) {
    closedCode = code
    if let continuation {
      self.continuation = nil
      continuation.resume(throwing: SyncTransportError.closed(code: code))
    }
  }
}

final class FakeTransport: SyncTransport {
  var httpHandler: (String, [String: String]) throws -> (text: String, code: Int) = { _, _ in ("", 200) }
  private(set) var httpRequests: [(url: String, headers: [String: String])] = []
  private(set) var wsURLs: [String] = []
  private(set) var connection: FakeWSConnection?

  func httpGet(url: String, headers: [String: String]) async throws -> (text: String, code: Int) {
    httpRequests.append((url, headers))
    return try httpHandler(url, headers)
  }

  func wsConnect(url: String) async throws -> WSConnection {
    wsURLs.append(url)
    let connection = FakeWSConnection()
    self.connection = connection
    return connection
  }
}

@MainActor
final class SyncClientTests: XCTestCase {
  private let fixtureKey = "ZTEwYWRjMzk0OWJhNTlhYg=="
  private let fixtureAuthEnc = "+axrvFwfOAYmiRqHyG+ocLtG80daWupZXwsAFXkdh3ME4J97YmBmY3zMTcFh7dharKRziYQulDdalxVWjM/qrQ+/VxD4Cpr6HkRWLm5zC60="
  private let fixtureKeyAuthEnc = "+axrvFwfOAYmiRqHyG+ocNmrpRl8yy0MTvyaZ3jUywM="
  private let fixtureConnectEnc = "vtTs+nlwkJnTuAri1B6LRKJT4lZOOIzVbXf6DfaJoTM="
  private let fixtureHelloEnc = "JDVwX/HD4niG7NGuHXQyTsWyxRmBIRaWxoOZvlFc/+o="
  private let fixtureRsaEnc = "iZ/NOZpemgsd4vEEAGPuvQH77pPLTDb4P703zp2S53VtxAncbzYOHthFNVj4/X3CEZTq9b+yMVmmxsiPeoIak4nRtwqRT8/V35hEicScqKyW3/l0VF1SXucmWEbEDIePIS9vm23lLSII0aKDQ36qvmrF857IplyXLus4EJ7SnxTY0G6hzhMazHhAPvNCFdJPJMpGMu9SXj5pC0iYcRkMd7UclMzsyLlr/vHOc11E6tDuDS64DbQVStxTPn2Mq6qiZ56P7Rlamezj0Ll7DrF7lXA3rWEDqeMbxadN7R5v8bSVh7EWcwLdrOf6B04rscp9P177E4NfXYuJToL43B55ww=="
  private let fixturePubPEM = "-----BEGIN PUBLIC KEY-----MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAp8ugWrFwNDCO09XSf26H6QOZC0kE1WLbmIxkpXF0B70nYzcYeY47IGPFtyMnQ2/oBvr/qHlnTS7TVF9rXPTR2YqFt3h+DveRjab6t2IOVft1yA/DVRzoh194DQHhnGYv2KJ4Cxj6C6aJwPg+OXQPZBUlfZRZvwyDDRDp2Q/UCyYOO27vHsRo/1pc47+ujmCIKvu7X1a1CmM2mgVNXESYX34+yWoHZDjs3UktvKk7BJHBCmOB2Tkp8z7QgdkjNH1cVGm5z1qN1euF8phyn5djI3kWLhEanONg/zwbousBGyqoqIOU6X6iJi2PYO7+9l4VpqdFt9L7DRaFZUcm8UZJiwIDAQAB-----END PUBLIC KEY-----"
  private let fixturePrivPEM = "-----BEGIN PRIVATE KEY-----MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQCny6BasXA0MI7T1dJ/bofpA5kLSQTVYtuYjGSlcXQHvSdjNxh5jjsgY8W3IydDb+gG+v+oeWdNLtNUX2tc9NHZioW3eH4O95GNpvq3Yg5V+3XID8NVHOiHX3gNAeGcZi/YongLGPoLponA+D45dA9kFSV9lFm/DIMNEOnZD9QLJg47bu8exGj/Wlzjv66OYIgq+7tfVrUKYzaaBU1cRJhffj7JagdkOOzdSS28qTsEkcEKY4HZOSnzPtCB2SM0fVxUabnPWo3V64XymHKfl2MjeRYuERqc42D/PBui6wEbKqiog5TpfqImLY9g7v72XhWmp0W30vsNFoVlRybxRkmLAgMBAAECggEAG919ikIoS4p61aQPOnldGa2ux0h/hH5P0IQUHMN8DOL1PQ1Dw8ACgqz/AxxT42ecpTgep9hNduxdTQgxmLTReqp97UuVx5+GbPs7bKPclJvXYft4KVTNKtoIYkSbNnFj5bqJa/JgZ/nmq4SuNLVY7vpyCOpPgyItS0ixRQpTYOxSKX3pHEkYHVbZJb26HKJc++iLwM+m/bbYvpA2WUamHKjUPLZ6nLbaAlUQB0q+PiesX/1+GHQIalJzVMYqAP70IFgq6/qPQCiJj6d6TbdxjmHvKsLyrmb/OG5eELPCUBwE2NU4HVTiQEMXcgz9OesYMXBiweNLe0YdTA4PR+plUQKBgQDootKt6NHKGdQ7+DOK1cG5euS6bvy2tyzaNe/pzPFQDxAQRB/ZRUxB6MzVV1pEnDG3HiWbcfDewrcdhvsEWaE/5/NooXKGdezcvZy8FyudXNvluJvQQKMlz7aPqRI6RR2R4TSsy7Y9wZiklXxUipRJfI7BBG67D8MJu58w/f+98QKBgQC4pbja2c7Pn6c2XrOZ09744TDlvT2kfItGlpwHrw5sxw1tUrBvCVsV+Z+hn2ao8+Kbmf0wfJ0a1QJ9x68qFTTtOFe1fBrsuDfrc6UAL93//xoZ04HvT5GFEca20cIH3Yj3wbhhQK1vJpTyk7zq640n1AoMPStpmRvpOTaZ3+azOwKBgCtn1e9k9V/EGflmghdxcsfsyiiO9NAStWexkKYK+yt45AJk85xSdbwGd9GGju0mR5BnK5UpWUv3ALudp9BT+OY3nQ70sK2t6xf0uP3PRPADl3PxUgE1TjuL2gBMB36fzridUHq9N6+mI5jx21Ta1ngvqWMSNKbqdfWm8Djv63vBAoGAEoh/v2exPGG39NsYh84eSTjBIa4W69WcXR9s1dCaUAzCqkBseRilTdVaUmyfb0HbcubH5P/8/N54e4t5Z23tfAn1s7+bLDtpUXawDw6+550BT6pNFmoUHxkjquHu6b8wqj2Fdi15uvhSZu6xPZsa9e5we74AB39Yr9YQRu2USFUCgYEAgMSCcpnQ4/StEWnAC72xrnrjaKHk9umooeG62saqTHs9En3utR9/AhZXT89K34BowqhWButUknPlv3SLj1kORl31dJa/hPsGbosWGbdN04ut1FDelC0zqKmvIo9lZwzCSQVEkXGNXfD/OcVNCQBWdj0DKUNUlnVwxvEEjmbeVrc=-----END PRIVATE KEY-----"
  private let fixtureListJSON = #"{"defaultList":[{"id":"s1","name":"Song One","singer":"Singer A","source":"kw","meta":{}}],"loveList":[],"userList":[{"id":"u1","name":"My List","source":"kw","list":[{"id":"s2","name":"Song Two","singer":"Singer B","source":"kg","interval":"03:21","meta":{"songmid":"m2"}}]}]}"#
  private let fixtureListMd5 = "3c40bed627c65bb7333fa63085ce0dc8"
  private let fixtureDislikeMd5 = "574b4da3ecbcb3e517882c5021d1c0a1"

  private var defaults: UserDefaults!
  private var library: UserLibraryStore!
  private var dislike: DislikeStore!
  private var transport: FakeTransport!
  private var client: SyncClient!
  private var suiteName: String!

  override func setUp() async throws {
    suiteName = "SyncClientTests.\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)!
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(suiteName, isDirectory: true)
    library = UserLibraryStore(directory: directory)
    dislike = DislikeStore(settings: LxSettings(defaults: defaults))
    transport = FakeTransport()
    client = makeClient()
  }

  override func tearDown() async throws {
    client.stop()
    defaults.removePersistentDomain(forName: suiteName)
    try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory
      .appendingPathComponent(suiteName, isDirectory: true))
  }

  private func makeClient(
    keyPair: @escaping () throws -> (publicKey: String, privateKey: String) = {
      (SyncClientTests.staticPubPEM, SyncClientTests.staticPrivPEM)
    },
    selectSyncMode: @escaping (String, String) async -> String = { _, _ in "overwrite_local_remote" }
  ) -> SyncClient {
    SyncClient(
      transport: transport,
      library: library,
      dislike: dislike,
      defaults: defaults,
      deviceName: { "iPhone" },
      keyPairProvider: keyPair,
      selectSyncMode: selectSyncMode
    )
  }

  private static let staticPubPEM = "-----BEGIN PUBLIC KEY-----MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAp8ugWrFwNDCO09XSf26H6QOZC0kE1WLbmIxkpXF0B70nYzcYeY47IGPFtyMnQ2/oBvr/qHlnTS7TVF9rXPTR2YqFt3h+DveRjab6t2IOVft1yA/DVRzoh194DQHhnGYv2KJ4Cxj6C6aJwPg+OXQPZBUlfZRZvwyDDRDp2Q/UCyYOO27vHsRo/1pc47+ujmCIKvu7X1a1CmM2mgVNXESYX34+yWoHZDjs3UktvKk7BJHBCmOB2Tkp8z7QgdkjNH1cVGm5z1qN1euF8phyn5djI3kWLhEanONg/zwbousBGyqoqIOU6X6iJi2PYO7+9l4VpqdFt9L7DRaFZUcm8UZJiwIDAQAB-----END PUBLIC KEY-----"
  private static let staticPrivPEM = "-----BEGIN PRIVATE KEY-----MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQCny6BasXA0MI7T1dJ/bofpA5kLSQTVYtuYjGSlcXQHvSdjNxh5jjsgY8W3IydDb+gG+v+oeWdNLtNUX2tc9NHZioW3eH4O95GNpvq3Yg5V+3XID8NVHOiHX3gNAeGcZi/YongLGPoLponA+D45dA9kFSV9lFm/DIMNEOnZD9QLJg47bu8exGj/Wlzjv66OYIgq+7tfVrUKYzaaBU1cRJhffj7JagdkOOzdSS28qTsEkcEKY4HZOSnzPtCB2SM0fVxUabnPWo3V64XymHKfl2MjeRYuERqc42D/PBui6wEbKqiog5TpfqImLY9g7v72XhWmp0W30vsNFoVlRybxRkmLAgMBAAECggEAG919ikIoS4p61aQPOnldGa2ux0h/hH5P0IQUHMN8DOL1PQ1Dw8ACgqz/AxxT42ecpTgep9hNduxdTQgxmLTReqp97UuVx5+GbPs7bKPclJvXYft4KVTNKtoIYkSbNnFj5bqJa/JgZ/nmq4SuNLVY7vpyCOpPgyItS0ixRQpTYOxSKX3pHEkYHVbZJb26HKJc++iLwM+m/bbYvpA2WUamHKjUPLZ6nLbaAlUQB0q+PiesX/1+GHQIalJzVMYqAP70IFgq6/qPQCiJj6d6TbdxjmHvKsLyrmb/OG5eELPCUBwE2NU4HVTiQEMXcgz9OesYMXBiweNLe0YdTA4PR+plUQKBgQDootKt6NHKGdQ7+DOK1cG5euS6bvy2tyzaNe/pzPFQDxAQRB/ZRUxB6MzVV1pEnDG3HiWbcfDewrcdhvsEWaE/5/NooXKGdezcvZy8FyudXNvluJvQQKMlz7aPqRI6RR2R4TSsy7Y9wZiklXxUipRJfI7BBG67D8MJu58w/f+98QKBgQC4pbja2c7Pn6c2XrOZ09744TDlvT2kfItGlpwHrw5sxw1tUrBvCVsV+Z+hn2ao8+Kbmf0wfJ0a1QJ9x68qFTTtOFe1fBrsuDfrc6UAL93//xoZ04HvT5GFEca20cIH3Yj3wbhhQK1vJpTyk7zq640n1AoMPStpmRvpOTaZ3+azOwKBgCtn1e9k9V/EGflmghdxcsfsyiiO9NAStWexkKYK+yt45AJk85xSdbwGd9GGju0mR5BnK5UpWUv3ALudp9BT+OY3nQ70sK2t6xf0uP3PRPADl3PxUgE1TjuL2gBMB36fzridUHq9N6+mI5jx21Ta1ngvqWMSNKbqdfWm8Djv63vBAoGAEoh/v2exPGG39NsYh84eSTjBIa4W69WcXR9s1dCaUAzCqkBseRilTdVaUmyfb0HbcubH5P/8/N54e4t5Z23tfAn1s7+bLDtpUXawDw6+550BT6pNFmoUHxkjquHu6b8wqj2Fdi15uvhSZu6xPZsa9e5we74AB39Yr9YQRu2USFUCgYEAgMSCcpnQ4/StEWnAC72xrnrjaKHk9umooeG62saqTHs9En3utR9/AhZXT89K34BowqhWButUknPlv3SLj1kORl31dJa/hPsGbosWGbdN04ut1FDelC0zqKmvIo9lZwzCSQVEkXGNXfD/OcVNCQBWdj0DKUNUlnVwxvEEjmbeVrc=-----END PRIVATE KEY-----"

  private func seedStoredKey() {
    let info = SyncKeyInfo(clientId: "c1", key: fixtureKey, serverName: "Mock")
    let data = try! JSONEncoder().encode(["mock1": info])
    defaults.set(data, forKey: "sync.authKeys")
  }

  private func stubHelloAndId() {
    let hello = SyncProtocol.helloMsg
    let id = SyncProtocol.idPrefix + "mock1"
    let helloEnc = fixtureHelloEnc
    transport.httpHandler = { url, _ in
      if url.hasSuffix("/hello") { return (hello, 200) }
      if url.hasSuffix("/id") { return (id, 200) }
      if url.hasSuffix("/ah") { return (helloEnc, 200) }
      return ("", 404)
    }
  }

  private func connectViaKeyAuth() async throws {
    seedStoredKey()
    stubHelloAndId()
    try await client.start(host: "http://127.0.0.1:9527", authCode: nil)
  }

  private func waitUntil(
    timeout: TimeInterval = 5,
    _ condition: @MainActor () -> Bool
  ) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
      if Date() > deadline { throw SyncClientError.timeout }
      try await Task.sleep(nanoseconds: 20_000_000)
    }
  }

  private struct WireMessage: Decodable {
    let name: String
    let path: [String]?
    let error: String?
    let data: JSONValue?
  }

  private func decodeSent(_ index: Int) throws -> WireMessage {
    let frame = try SyncFrame.decode(transport.connection!.sent[index])
    return try JSONDecoder().decode(WireMessage.self, from: Data(frame.utf8))
  }

  private func pushCall(name: String, path: [String], data: [JSONValue] = []) throws {
    let args = try JSONEncoder().encode(data)
    let pathJSON = try JSONEncoder().encode(path)
    let json = #"{"name":"\#(name)","path":\#(String(data: pathJSON, encoding: .utf8)!),"data":\#(String(data: args, encoding: .utf8)!)}"#
    transport.connection!.push(try SyncFrame.encode(json))
  }

  private func pushResponse(name: String, error: String? = nil, data: JSONValue? = nil) throws {
    var json = #"{"name":"\#(name)""#
    if let error {
      json += #","error":"\#(error)"}"#
    } else if let data {
      let encoded = try JSONEncoder().encode(data)
      json += #","error":null,"data":\#(String(data: encoded, encoding: .utf8)!)}"#
    } else {
      json += #","error":null}"#
    }
    transport.connection!.push(try SyncFrame.encode(json))
  }

  // MARK: - Handshake

  func testCodeAuthMessageMatchesNodeFixture() async throws {
    client = makeClient(keyPair: {
      ("-----BEGIN PUBLIC KEY-----TESTPUBLICKEY-----END PUBLIC KEY-----", self.fixturePrivPEM)
    })
    transport.httpHandler = { url, _ in
      if url.hasSuffix("/hello") { return (SyncProtocol.helloMsg, 200) }
      if url.hasSuffix("/id") { return (SyncProtocol.idPrefix + "mock1", 200) }
      if url.hasSuffix("/ah") { return (self.fixtureRsaEnc, 200) }
      return ("", 404)
    }
    do {
      try await client.start(host: "http://127.0.0.1:9527", authCode: "123456")
      XCTFail("expected authFailed because response decrypts to helloMsg, not KeyInfo")
    } catch {
      XCTAssertEqual(error as? SyncClientError, .authFailed)
    }
    let ah = try XCTUnwrap(transport.httpRequests.first { $0.url.hasSuffix("/ah") })
    XCTAssertEqual(ah.headers["m"], fixtureAuthEnc)
    XCTAssertNil(ah.headers["i"])
  }

  func testCodeAuthDecryptsKeyInfoAndPersistsPerServerId() async throws {
    let info = SyncKeyInfo(clientId: "c1", key: fixtureKey, serverName: "Mock")
    let infoJSON = String(data: try JSONEncoder().encode(info), encoding: .utf8)!
    let response = try XCTUnwrap(SyncCrypto.rsaEncrypt(Data(infoJSON.utf8), publicKeyPEM: fixturePubPEM))
    transport.httpHandler = { url, _ in
      if url.hasSuffix("/hello") { return (SyncProtocol.helloMsg, 200) }
      if url.hasSuffix("/id") { return (SyncProtocol.idPrefix + "mock1", 200) }
      if url.hasSuffix("/ah") { return (response, 200) }
      return ("", 404)
    }
    try await client.start(host: "http://127.0.0.1:9527", authCode: "123456")
    let stored = try XCTUnwrap(defaults.data(forKey: "sync.authKeys"))
    let keys = try JSONDecoder().decode([String: SyncKeyInfo].self, from: stored)
    XCTAssertEqual(keys["mock1"], info)
    let wsURL = try XCTUnwrap(transport.wsURLs.first)
    XCTAssertTrue(wsURL.hasPrefix("ws://127.0.0.1:9527/socket?i=c1&t="))
    XCTAssertTrue(wsURL.contains(fixtureConnectEnc.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!))
  }

  func testKeyAuthHeadersAndSocketURL() async throws {
    try await connectViaKeyAuth()
    let ah = try XCTUnwrap(transport.httpRequests.first { $0.url.hasSuffix("/ah") })
    XCTAssertEqual(ah.headers["i"], "c1")
    XCTAssertEqual(ah.headers["m"], fixtureKeyAuthEnc)
    let encodedConnect = fixtureConnectEnc.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
    XCTAssertEqual(transport.wsURLs.first, "ws://127.0.0.1:9527/socket?i=c1&t=\(encodedConnect)")
  }

  func testMissingAuthCodeThrows() async throws {
    stubHelloAndId()
    do {
      try await client.start(host: "http://127.0.0.1:9527", authCode: nil)
      XCTFail("expected missingAuthCode")
    } catch {
      XCTAssertEqual(error as? SyncClientError, .missingAuthCode)
    }
  }

  func testHelloMismatchThrowsConnectServiceFailed() async throws {
    transport.httpHandler = { url, _ in
      if url.hasSuffix("/hello") { return ("not a sync server", 200) }
      return ("", 404)
    }
    do {
      try await client.start(host: "http://127.0.0.1:9527", authCode: "123456")
      XCTFail("expected connectServiceFailed")
    } catch {
      XCTAssertEqual(error as? SyncClientError, .connectServiceFailed)
    }
  }

  func testKeyAuthWrongResponseThrowsAuthFailed() async throws {
    seedStoredKey()
    transport.httpHandler = { url, _ in
      if url.hasSuffix("/hello") { return (SyncProtocol.helloMsg, 200) }
      if url.hasSuffix("/id") { return (SyncProtocol.idPrefix + "mock1", 200) }
      if url.hasSuffix("/ah") { return ("garbage", 200) }
      return ("", 404)
    }
    do {
      try await client.start(host: "http://127.0.0.1:9527", authCode: nil)
      XCTFail("expected authFailed")
    } catch {
      XCTAssertEqual(error as? SyncClientError, .authFailed)
    }
  }

  // MARK: - RPC

  func testRpcCallResponseCorrelation() async throws {
    try await connectViaKeyAuth()
    async let result = client.call(path: ["list", "sync", "do_thing"], data: [.string("arg")])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    let call = try decodeSent(0)
    XCTAssertTrue(call.name.hasPrefix("list.sync.do_thing__"))
    XCTAssertEqual(call.path, ["list", "sync", "do_thing"])
    XCTAssertEqual(call.data, .array([.string("arg")]))
    try pushResponse(name: call.name, data: .string("ok"))
    let value = try await result
    XCTAssertEqual(value, .string("ok"))
  }

  func testRpcErrorResponseThrows() async throws {
    try await connectViaKeyAuth()
    async let result = client.call(path: ["boom"], data: [])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    let call = try decodeSent(0)
    try pushResponse(name: call.name, error: "boom happened")
    do {
      _ = try await result
      XCTFail("expected error")
    } catch {
      XCTAssertEqual((error as? SyncClientError)?.message, "boom happened")
    }
  }

  func testRpcLongFrameRoundTrip() async throws {
    try await connectViaKeyAuth()
    let long = String(repeating: "lx-music sync payload 中文 ", count: 200)
    async let result = client.call(path: ["echo"], data: [.string(long)])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    let frame = transport.connection!.sent[0]
    XCTAssertTrue(frame.hasPrefix("cg_"))
    let call = try decodeSent(0)
    XCTAssertEqual(call.data, .array([.string(long)]))
    try pushResponse(name: call.name, data: .string(long))
    let value = try await result
    XCTAssertEqual(value, .string(long))
  }

  func testUnknownHandlerRespondsError() async throws {
    try await connectViaKeyAuth()
    try pushCall(name: "srv1", path: ["nope"])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    let response = try decodeSent(0)
    XCTAssertEqual(response.name, "srv1")
    XCTAssertEqual(response.error, "nope is not defined")
  }

  // MARK: - Ping watchdog / backoff

  func testPingWatchdogIsExpired() {
    let now = Date()
    XCTAssertFalse(PingWatchdog.isExpired(last: now, now: now))
    XCTAssertFalse(PingWatchdog.isExpired(last: now.addingTimeInterval(-30), now: now))
    XCTAssertTrue(PingWatchdog.isExpired(last: now.addingTimeInterval(-31), now: now))
    XCTAssertTrue(PingWatchdog.isExpired(last: now.addingTimeInterval(-60), now: now))
  }

  func testBackoffSequence() {
    let inputs = [0, 1, 2, 3, 4, 5, 20, 100]
    let expected = [2000, 2000, 5000, 5000, 8000, 8000, 30000, 30000]
    XCTAssertEqual(inputs.map { SyncProtocol.backoffMs(failedNum: $0) }, expected)
  }

  // MARK: - Modules

  func testGetEnabledFeaturesReturnsVersionOne() async throws {
    try await connectViaKeyAuth()
    try pushCall(name: "srv1", path: ["getEnabledFeatures"], data: [
      .string("server"), .object(["list": .number(1), "dislike": .number(1)]),
    ])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    let response = try decodeSent(0)
    XCTAssertEqual(response.name, "srv1")
    XCTAssertNil(response.error)
    XCTAssertEqual(response.data, .object(["list": .number(1), "dislike": .number(1)]))
  }

  func testFinishedSetsStatusConnected() async throws {
    try await connectViaKeyAuth()
    XCTAssertEqual(client.status, SyncStatus(status: false, message: "Wait syncing..."))
    try pushCall(name: "srv1", path: ["finished"])
    try await waitUntil { self.client.status.status }
    XCTAssertEqual(client.status, SyncStatus(status: true, message: ""))
  }

  func testListCodecProducesNodeFixtureJSON() throws {
    let song1 = MusicInfo(id: "s1", name: "Song One", singer: "Singer A", source: "kw")
    let song2 = MusicInfo(id: "s2", name: "Song Two", singer: "Singer B", source: "kg", interval: "03:21", meta: ["songmid": .string("m2")])
    library.replace(with: UserLibrarySnapshot(playlists: [
      UserPlaylist(id: UserLibraryStore.loveID, name: "我的收藏", isLoved: true),
      UserPlaylist(id: UserLibraryStore.defaultID, name: "试听列表", songs: [song1]),
      UserPlaylist(id: "u1", name: "My List", songs: [song2], source: "kw"),
    ]))
    let data = try SyncListCodec.encode(SyncListCodec.listData(from: library))
    XCTAssertEqual(String(data: data, encoding: .utf8), fixtureListJSON)
  }

  func testListSyncGetMd5MatchesNodeFixture() async throws {
    let song1 = MusicInfo(id: "s1", name: "Song One", singer: "Singer A", source: "kw")
    let song2 = MusicInfo(id: "s2", name: "Song Two", singer: "Singer B", source: "kg", interval: "03:21", meta: ["songmid": .string("m2")])
    library.replace(with: UserLibrarySnapshot(playlists: [
      UserPlaylist(id: UserLibraryStore.loveID, name: "我的收藏", isLoved: true),
      UserPlaylist(id: UserLibraryStore.defaultID, name: "试听列表", songs: [song1]),
      UserPlaylist(id: "u1", name: "My List", songs: [song2], source: "kw"),
    ]))
    try await connectViaKeyAuth()
    try pushCall(name: "srv1", path: ["list_sync_get_md5"])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    let response = try decodeSent(0)
    XCTAssertEqual(response.data, .string(fixtureListMd5))
  }

  func testListSyncGetSyncModeReturnsClosureResult() async throws {
    var received: [(String, String)] = []
    client = makeClient(selectSyncMode: { serverName, module in
      received.append((serverName, module))
      return "merge_local_remote"
    })
    try await connectViaKeyAuth()
    try pushCall(name: "srv1", path: ["list_sync_get_sync_mode"])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    let response = try decodeSent(0)
    XCTAssertEqual(response.data, .string("merge_local_remote"))
    XCTAssertEqual(received.first?.0, "Mock")
    XCTAssertEqual(received.first?.1, "list")
  }

  func testListSyncSetListDataOverwritesLibrary() async throws {
    try await connectViaKeyAuth()
    let remote = #"{"defaultList":[{"id":"r1","name":"Remote","singer":"R","source":"kw","meta":{}}],"loveList":[{"id":"r2","name":"Loved","singer":"L","source":"kg","meta":{}}],"userList":[{"id":"remote_list","name":"Remote List","list":[]}]}"#
    try pushCall(name: "srv1", path: ["list_sync_set_list_data"], data: [
      .object(decodeJSON(remote)),
    ])
    try await waitUntil { self.library.playlist(id: "remote_list") != nil }
    XCTAssertEqual(library.defaultList.songs.map(\.id), ["r1"])
    XCTAssertEqual(library.lovedSongs.map(\.id), ["r2"])
    XCTAssertEqual(library.playlist(id: "remote_list")?.name, "Remote List")
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    XCTAssertNil(try decodeSent(0).error)
  }

  func testDislikeHandlers() async throws {
    dislike.overwrite("alpha@beta\ngamma")
    try await connectViaKeyAuth()
    try pushCall(name: "srv1", path: ["dislike_sync_get_md5"])
    try await waitUntil { self.transport.connection?.sent.count == 1 }
    XCTAssertEqual(try decodeSent(0).data, .string(fixtureDislikeMd5))

    try pushCall(name: "srv2", path: ["dislike_sync_set_list_data"], data: [.string("x@y\nz")])
    try await waitUntil { self.dislike.rules.canonical == "x@y\nz" }
    try pushCall(name: "srv3", path: ["dislike_sync_get_list_data"])
    try await waitUntil { self.transport.connection?.sent.count == 3 }
    XCTAssertEqual(try decodeSent(2).data, .string("x@y\nz"))
  }

  func testLocalListChangePushesOverwriteAfterFinished() async throws {
    try await connectViaKeyAuth()
    try pushCall(name: "srv1", path: ["list_sync_finished"])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    library.add(MusicInfo(id: "n1", name: "New", singer: "S", source: "kw"), to: UserLibraryStore.defaultID)
    try await waitUntil { self.transport.connection?.sent.count == 2 }
    let push = try decodeSent(1)
    XCTAssertEqual(push.path, ["onListSyncAction"])
    let action = push.data?.arrayValue?.first?.objectValue
    XCTAssertEqual(action?["action"], .string("list_data_overwrite"))
    XCTAssertNotNil(action?["data"]?.objectValue?["defaultList"])
  }

  func testLocalDislikeChangePushesOverwriteAfterFinished() async throws {
    try await connectViaKeyAuth()
    try pushCall(name: "srv1", path: ["dislike_sync_finished"])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    dislike.add(name: "New", singer: "Rule")
    try await waitUntil { self.transport.connection?.sent.count == 2 }
    let push = try decodeSent(1)
    XCTAssertEqual(push.path, ["onDislikeSyncAction"])
    let action = push.data?.arrayValue?.first?.objectValue
    XCTAssertEqual(action?["action"], .string("dislike_data_overwrite"))
    XCTAssertEqual(action?["data"], .string(dislike.rules.canonical))
  }

  func testRemoteListActionOverwritesWithoutEcho() async throws {
    try await connectViaKeyAuth()
    try pushCall(name: "srv1", path: ["list_sync_finished"])
    try await waitUntil { self.transport.connection?.sent.isEmpty == false }
    let remote = #"{"defaultList":[],"loveList":[{"id":"r9","name":"Remote Love","singer":"R","source":"kw","meta":{}}],"userList":[]}"#
    try pushCall(name: "srv2", path: ["onListSyncAction"], data: [
      .object(["action": .string("list_data_overwrite"), "data": .object(decodeJSON(remote))]),
    ])
    try await waitUntil { self.library.lovedSongs.map(\.id) == ["r9"] }
    try await Task.sleep(nanoseconds: 150_000_000)
    XCTAssertEqual(transport.connection?.sent.count, 2)
  }

  private func decodeJSON(_ json: String) -> [String: JSONValue] {
    let value = try! JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
    return value.objectValue!
  }
}
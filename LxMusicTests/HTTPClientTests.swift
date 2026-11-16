import XCTest
@testable import LxMusic

final class HTTPClientTests: XCTestCase {
  override func tearDown() {
    MockURLProtocol.handler = nil
    super.tearDown()
  }

  private func makeClient() -> HTTPClient {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockURLProtocol.self]
    return HTTPClient(session: URLSession(configuration: configuration))
  }

  func testGETUsesDefaultUserAgent() {
    MockURLProtocol.handler = { request in
      XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), HTTPClient.defaultUserAgent)
      let response = HTTPURLResponse(
        url: request.url!,
        statusCode: 200,
        httpVersion: nil,
        headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data("{\"code\":0}".utf8))
    }

    let expectation = expectation(description: "response")
    makeClient().request(url: "https://example.com/api", options: [:]) { result in
      switch result {
      case .success(let response):
        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(response.body, "{\"code\":0}")
        XCTAssertFalse(response.isBinary)
      case .failure(let error):
        XCTFail("\(error)")
      }
      expectation.fulfill()
    }
    wait(for: [expectation], timeout: 2)
  }

  func testInvalidUTF8IsReplacedInsteadOfDroppingBody() {
    MockURLProtocol.handler = { request in
      let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      // "很" truncated to two bytes followed by ".&#46;"
      return (response, Data([0x7b, 0x22, 0x61, 0x22, 0x3a, 0xe5, 0xbe, 0x2e, 0x7d]))
    }

    let expectation = expectation(description: "response")
    makeClient().request(url: "https://example.com/api", options: [:]) { result in
      if case .success(let response) = result {
        XCTAssertFalse(response.body.isEmpty)
        XCTAssertTrue(response.body.contains("\u{FFFD}"))
      } else {
        XCTFail("expected success")
      }
      expectation.fulfill()
    }
    wait(for: [expectation], timeout: 2)
  }

  func testTransportErrorReportsURLAndCode() {
    MockURLProtocol.handler = { _ in
      throw URLError(.cannotConnectToHost)
    }

    let expectation = expectation(description: "response")
    makeClient().request(url: "https://example.com/api", options: [:]) { result in
      if case .failure(let error) = result {
        XCTAssertTrue(error.localizedDescription.contains("https://example.com/api"))
        XCTAssertTrue(error.localizedDescription.contains("\(URLError.Code.cannotConnectToHost.rawValue)"))
      } else {
        XCTFail("expected failure")
      }
      expectation.fulfill()
    }
    wait(for: [expectation], timeout: 2)
  }

  func testFormBodyIsURLEncoded() {
    MockURLProtocol.handler = { request in
      let body = Self.bodyData(of: request).flatMap { String(data: $0, encoding: .utf8) }
      XCTAssertEqual(
        body?.split(separator: "&").map(String.init).sorted(),
        ["a=1", "b=x%20y"]
      )
      XCTAssertEqual(
        request.value(forHTTPHeaderField: "Content-Type"),
        "application/x-www-form-urlencoded"
      )
      let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (response, Data())
    }

    let expectation = expectation(description: "response")
    let options: [String: Any] = [
      "method": "post",
      "form": ["a": "1", "b": "x y"],
    ]
    makeClient().request(url: "https://example.com/api", options: options) { _ in
      expectation.fulfill()
    }
    wait(for: [expectation], timeout: 2)
  }

  func testBinaryBodyIsBase64Encoded() {
    MockURLProtocol.handler = { request in
      let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (response, Data([0x00, 0xff]))
    }

    let expectation = expectation(description: "response")
    makeClient().request(url: "https://example.com/api", options: ["binary": true]) { result in
      if case .success(let response) = result {
        XCTAssertTrue(response.isBinary)
        XCTAssertEqual(response.body, "AP8=")
      } else {
        XCTFail("unexpected failure")
      }
      expectation.fulfill()
    }
    wait(for: [expectation], timeout: 2)
  }

  private static func bodyData(of request: URLRequest) -> Data? {
    if let body = request.httpBody { return body }
    guard let stream = request.httpBodyStream else { return nil }
    stream.open()
    defer { stream.close() }
    var data = Data()
    let bufferSize = 1024
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
    defer { buffer.deallocate() }
    while stream.hasBytesAvailable {
      let read = stream.read(buffer, maxLength: bufferSize)
      if read <= 0 { break }
      data.append(buffer, count: read)
    }
    return data
  }
}

final class LockedBox<Value> {
  private let lock = NSLock()
  private var storage: Value

  init(_ value: Value) {
    storage = value
  }

  var value: Value {
    get {
      lock.lock()
      defer { lock.unlock() }
      return storage
    }
    set {
      lock.lock()
      defer { lock.unlock() }
      storage = newValue
    }
  }
}

final class MockURLProtocol: URLProtocol {
  static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let handler = Self.handler else { return }
    do {
      let (response, data) = try handler(request)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    } catch {
      client?.urlProtocol(self, didFailWithError: error)
    }
  }

  override func stopLoading() {}
}

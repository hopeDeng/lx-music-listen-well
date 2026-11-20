import XCTest
import JavaScriptCore
@testable import LxMusic

final class SourceRuntimeUtilsTests: XCTestCase {
  private func evalUtils(_ js: String) -> String? {
    let context = SourceRuntime.makeUtilsTestContext()
    context.evaluateScript(js)
    return context.objectForKeyedSubscript("result")?.toString()
  }

  func testBufferBase64RoundTrip() {
    XCTAssertEqual(
      evalUtils("var result = utils.buffer.bufToString(utils.buffer.from('hello 洛雪', 'utf8'), 'base64')"),
      Data("hello 洛雪".utf8).base64EncodedString()
    )
  }

  func testBufferFromBase64() {
    XCTAssertEqual(
      evalUtils("var result = utils.buffer.bufToString(utils.buffer.from('aGVsbG8=', 'base64'), 'utf8')"),
      "hello"
    )
  }

  func testBufferHex() {
    XCTAssertEqual(
      evalUtils("var result = utils.buffer.bufToString(utils.buffer.from([0x68,0x69]), 'hex')"),
      "6869"
    )
  }

  func testRandomBytesLength() {
    XCTAssertEqual(
      evalUtils("var result = String(utils.crypto.randomBytes(16).length)"),
      "16"
    )
  }

  func testZlibRoundTrip() {
    XCTAssertEqual(
      evalUtils("var result = utils.buffer.bufToString(utils.zlib.inflate(utils.zlib.deflate(utils.buffer.from('洛雪 zlib roundtrip', 'utf8'))), 'utf8')"),
      "洛雪 zlib roundtrip"
    )
  }

  func testZlibInflateExternalZlibData() {
    // node zlib.deflateSync(Buffer.from('hello')).toString('base64') 实测 fixture
    XCTAssertEqual(
      evalUtils("var result = utils.buffer.bufToString(utils.zlib.inflate(utils.buffer.from('eJzLSM3JyQcABiwCFQ==', 'base64')), 'utf8')"),
      "hello"
    )
  }
}
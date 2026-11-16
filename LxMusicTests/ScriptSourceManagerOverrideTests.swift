import XCTest
@testable import LxMusic

final class ScriptSourceManagerOverrideTests: XCTestCase {
  func testApplyServerOverrideReplacesDefaults() {
    let script = """
    const API_URL = 'http://43.248.185.248:9763'
    const API_KEY = 'lxmusicisyyds'
    """
    let result = ScriptSourceManager.applyServerOverride(
      script, apiURL: "https://api.example.com", apiKey: "secret"
    )
    XCTAssertTrue(result.contains("const API_URL = 'https://api.example.com'"))
    XCTAssertTrue(result.contains("const API_KEY = 'secret'"))
  }

  func testApplyServerOverrideKeepsDefaultsWhenEmpty() {
    let script = "const API_URL = 'http://old'\nconst API_KEY = 'old'"
    let result = ScriptSourceManager.applyServerOverride(script, apiURL: "", apiKey: "")
    XCTAssertEqual(result, script)
  }

  func testApplyServerOverrideEscapesQuotes() {
    let script = "const API_KEY = 'old'"
    let result = ScriptSourceManager.applyServerOverride(script, apiURL: "", apiKey: "a'b")
    XCTAssertTrue(result.contains(#"const API_KEY = 'a\'b'"#))
  }
}

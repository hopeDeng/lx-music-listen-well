import XCTest
@testable import LxMusic

final class QualityResolverTests: XCTestCase {
  func testDefault128k() {
    XCTAssertEqual(QualityResolver.resolve(selected: "128k", song: ["flac", "320k", "128k"], source: ["flac", "320k", "128k"]), "128k")
  }
  func testSelectedFlacSupported() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac", song: ["flac", "320k", "128k"], source: ["flac", "320k", "128k"]), "flac")
  }
  func testDowngradeWhenSongLacksFlac() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac", song: ["320k", "128k"], source: ["flac", "320k", "128k"]), "320k")
  }
  func testDowngradeWhenSourceLacks() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac24bit", song: ["flac24bit", "flac", "320k", "128k"], source: ["320k", "128k"]), "320k")
  }
  func testFallback128kWhenNothingUsable() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac", song: ["96k"], source: ["96k"]), "128k")
  }
  func testNilSongSupportsTriesSourceOnly() {
    XCTAssertEqual(QualityResolver.resolve(selected: "flac24bit", song: nil, source: ["flac", "128k"]), "flac")
  }
  func testSelected320kSkipsFlac() {
    XCTAssertEqual(QualityResolver.resolve(selected: "320k", song: ["flac", "320k", "128k"], source: ["flac", "320k", "128k"]), "320k")
  }
}
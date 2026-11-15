import XCTest
@testable import LxMusic

final class OnlineSourceCacheTests: XCTestCase {
  func testStoresAndReadsValue() {
    let cache = OnlineSourceCache(ttl: 60)
    cache.set("value", for: "key")
    XCTAssertEqual(cache.value(for: "key"), "value")
  }

  func testExpiresAfterTTL() {
    let cache = OnlineSourceCache(ttl: 0.05)
    cache.set("value", for: "key")
    let expectation = expectation(description: "expired")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { expectation.fulfill() }
    wait(for: [expectation], timeout: 1)
    XCTAssertNil(cache.value(for: "key"))
  }
}

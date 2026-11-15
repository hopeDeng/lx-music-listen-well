import XCTest
@testable import LxMusic

final class SmokeTests: XCTestCase {
  @MainActor
  func testAppContainerCanBeCreated() {
    _ = AppContainer()
  }
}

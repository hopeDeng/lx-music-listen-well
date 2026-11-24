import XCTest
import CoreGraphics
@testable import LxMusic

final class FlowLayoutMathTests: XCTestCase {
  func testEmptySizesProducesZeroHeight() {
    let result = FlowLayoutMath.layout(sizes: [], containerWidth: 320, spacing: 10, lineSpacing: 8)
    XCTAssertTrue(result.placements.isEmpty)
    XCTAssertEqual(result.height, 0)
  }

  func testSingleItemPlacedAtOrigin() {
    let result = FlowLayoutMath.layout(
      sizes: [CGSize(width: 60, height: 20)],
      containerWidth: 320,
      spacing: 10,
      lineSpacing: 8
    )
    XCTAssertEqual(result.placements, [.init(x: 0, y: 0)])
    XCTAssertEqual(result.height, 20)
  }

  func testItemsWrapAndUseMaxLineHeight() {
    let result = FlowLayoutMath.layout(
      sizes: [
        CGSize(width: 100, height: 20),
        CGSize(width: 100, height: 30),
        CGSize(width: 100, height: 20),
      ],
      containerWidth: 250,
      spacing: 10,
      lineSpacing: 8
    )
    XCTAssertEqual(result.placements, [
      .init(x: 0, y: 0),
      .init(x: 110, y: 0),
      .init(x: 0, y: 38),
    ])
    XCTAssertEqual(result.height, 58)
  }

  func testLineSpacingAppliedBetweenMultipleLines() {
    let result = FlowLayoutMath.layout(
      sizes: [
        CGSize(width: 100, height: 20),
        CGSize(width: 100, height: 20),
        CGSize(width: 100, height: 20),
        CGSize(width: 100, height: 20),
      ],
      containerWidth: 250,
      spacing: 10,
      lineSpacing: 8
    )
    XCTAssertEqual(result.placements.map(\.y), [0, 0, 28, 28])
    XCTAssertEqual(result.height, 48)
  }

  func testZeroWidthKeepsSingleLineWithoutHeightExplosion() {
    let result = FlowLayoutMath.layout(
      sizes: [
        CGSize(width: 60, height: 20),
        CGSize(width: 60, height: 20),
      ],
      containerWidth: 0,
      spacing: 10,
      lineSpacing: 8
    )
    XCTAssertEqual(result.placements.map(\.y), [0, 0])
    XCTAssertEqual(result.height, 20)
  }
}

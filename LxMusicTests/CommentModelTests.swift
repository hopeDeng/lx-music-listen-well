import XCTest
@testable import LxMusic

final class CommentModelTests: XCTestCase {
  func testRawMapping() throws {
    let raw: [String: JSONValue] = [
      "id": .string("c1"), "text": .string("好听"), "userName": .string("u"),
      "avatar": .string("https://a/b.jpg"), "timeStr": .string("昨天"),
      "location": .string("广东"), "likedCount": .number(7), "replyNum": .number(2),
      "reply": .array([.object([
        "id": .string("r1"), "text": .string("回复"), "userName": .string("u2"),
        "timeStr": .string("今天"), "likedCount": .number(1),
      ])]),
    ]
    let c = try XCTUnwrap(OnlineComment(raw: raw))
    XCTAssertEqual(c.likedCount, 7)
    XCTAssertEqual(c.location, "广东")
    XCTAssertEqual(c.replies.count, 1)
    XCTAssertEqual(c.replyCount, 2)
  }
  func testEmptyTextNil() {
    XCTAssertNil(OnlineComment(raw: ["text": .string("  ")]))
  }
  func testReplyCountAtLeastReplies() throws {
    let raw: [String: JSONValue] = ["text": .string("t"), "replyNum": .number(0),
      "reply": .array([.object(["text": .string("r")])])]
    let c = try XCTUnwrap(OnlineComment(raw: raw))
    XCTAssertEqual(c.replyCount, 1)
  }

  /// S7-T3：images 字段解析（字符串数组，过滤非字符串/空串）。
  func testImagesParsing() throws {
    let raw: [String: JSONValue] = [
      "text": .string("带图评论"),
      "images": .array([
        .string("https://i/a.jpg"),
        .string("https://i/b.png"),
        .string(""),
        .number(3),
      ]),
    ]
    let c = try XCTUnwrap(OnlineComment(raw: raw))
    XCTAssertEqual(c.images, ["https://i/a.jpg", "https://i/b.png"])
  }

  func testImagesDefaultsToEmpty() throws {
    let c = try XCTUnwrap(OnlineComment(raw: ["text": .string("无图")]))
    XCTAssertEqual(c.images, [])
  }
}
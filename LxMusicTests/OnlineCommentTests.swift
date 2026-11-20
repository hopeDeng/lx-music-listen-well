import XCTest
@testable import LxMusic

final class OnlineCommentTests: XCTestCase {
  func testParsesCommentAndReplies() throws {
    let raw: [String: JSONValue] = [
      "id": .number(12),
      "text": .string("好听"),
      "userName": .string("小林"),
      "avatar": .string("https://i/a.jpg"),
      "timeStr": .string("2026-11-16"),
      "location": .string("上海"),
      "likedCount": .number(33),
      "replyNum": .number(5),
      "reply": .array([
        .object([
          "id": .string("r1"),
          "text": .string("同感"),
          "userName": .string("阿青"),
          "likedCount": .number(2),
        ]),
        .object([
          "id": .string("r2"),
          "text": .string("   "),
          "userName": .string("无效"),
        ]),
      ]),
    ]

    let comment = try XCTUnwrap(OnlineComment(raw: raw))
    XCTAssertEqual(comment.id, "12")
    XCTAssertEqual(comment.text, "好听")
    XCTAssertEqual(comment.userName, "小林")
    XCTAssertEqual(comment.avatar, "https://i/a.jpg")
    XCTAssertEqual(comment.timeStr, "2026-11-16")
    XCTAssertEqual(comment.location, "上海")
    XCTAssertEqual(comment.likedCount, 33)
    XCTAssertEqual(comment.replyCount, 5)
    XCTAssertEqual(comment.replies.count, 1)
    XCTAssertEqual(comment.replies.first?.userName, "阿青")
    XCTAssertEqual(comment.replies.first?.likedCount, 2)
  }

  func testRejectsEmptyText() {
    XCTAssertNil(OnlineComment(raw: ["id": .string("1"), "text": .string("   ")]))
    XCTAssertNil(OnlineComment(raw: ["id": .string("1")]))
  }

  func testDefaultsWhenFieldsMissing() throws {
    let comment = try XCTUnwrap(OnlineComment(raw: ["text": .string("hi")]))
    XCTAssertFalse(comment.id.isEmpty)
    XCTAssertEqual(comment.userName, "匿名用户")
    XCTAssertNil(comment.avatar)
    XCTAssertNil(comment.timeStr)
    XCTAssertNil(comment.location)
    XCTAssertEqual(comment.likedCount, 0)
    XCTAssertEqual(comment.replyCount, 0)
    XCTAssertTrue(comment.replies.isEmpty)
  }

  func testEmptyAvatarBecomesNil() throws {
    let comment = try XCTUnwrap(OnlineComment(raw: ["text": .string("hi"), "avatar": .string("")]))
    XCTAssertNil(comment.avatar)
  }

  func testReplyCountUsesParsedRepliesWhenLarger() throws {
    let raw: [String: JSONValue] = [
      "text": .string("主评论"),
      "reply": .array([
        .object(["text": .string("回复一")]),
        .object(["text": .string("回复二")]),
      ]),
    ]
    let comment = try XCTUnwrap(OnlineComment(raw: raw))
    XCTAssertEqual(comment.replyCount, 2)
  }
}

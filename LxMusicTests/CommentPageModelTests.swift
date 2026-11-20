import XCTest
@testable import LxMusic

/// 脚本化评论服务：按页返回预置结果或抛错，记录调用序列。
final class FakeCommentService: CommentProviding {
  struct Call: Equatable {
    let page: Int
    let hot: Bool
    let limit: Int
  }

  private(set) var calls: [Call] = []
  var handler: (Int) throws -> OnlineCommentPage

  init(handler: @escaping (Int) throws -> OnlineCommentPage) {
    self.handler = handler
  }

  func comments(
    source: String,
    song: MusicInfo,
    page: Int,
    limit: Int,
    hot: Bool
  ) async throws -> OnlineCommentPage {
    calls.append(Call(page: page, hot: hot, limit: limit))
    return try handler(page)
  }
}

@MainActor
final class CommentPageModelTests: XCTestCase {
  private let song = MusicInfo(id: "s1", name: "晴天", singer: "周杰伦", source: "kw")

  private func comment(_ id: String, text: String = "好听") -> OnlineComment {
    OnlineComment(raw: ["id": .string(id), "text": .string(text), "userName": .string("u")])!
  }

  private func page(_ comments: [OnlineComment], page: Int = 1, total: Int = 10, hasMore: Bool) -> OnlineCommentPage {
    OnlineCommentPage(comments: comments, total: total, page: page, hasMore: hasMore)
  }

  private func model(_ service: FakeCommentService, hot: Bool = true) -> CommentPageModel {
    CommentPageModel(song: song, hot: hot, service: service)
  }

  // (a) 首次加载成功：追加列表，hasMore 决定 idle / end
  func testFirstLoadSuccessIdleWhenHasMore() async {
    let service = FakeCommentService { _ in
      self.page([self.comment("c1"), self.comment("c2")], hasMore: true)
    }
    let m = model(service)
    await m.load()
    XCTAssertEqual(m.comments.map(\.id), ["c1", "c2"])
    XCTAssertEqual(m.status, .idle)
    XCTAssertEqual(m.total, 10)
    XCTAssertEqual(service.calls, [.init(page: 1, hot: true, limit: 15)])
  }

  func testFirstLoadSuccessEndWhenNoMore() async {
    let service = FakeCommentService { _ in
      self.page([self.comment("c1")], hasMore: false)
    }
    let m = model(service)
    await m.load()
    XCTAssertEqual(m.status, .end)
    XCTAssertEqual(m.comments.count, 1)
  }

  // (b) 追加按 id 去重
  func testLoadMoreDedupesByID() async {
    let service = FakeCommentService { page in
      page == 1
        ? self.page([self.comment("c1")], hasMore: true)
        : self.page([self.comment("c1"), self.comment("c2")], page: 2, hasMore: false)
    }
    let m = model(service)
    await m.load()
    await m.loadMore()
    XCTAssertEqual(m.comments.map(\.id), ["c1", "c2"])
    XCTAssertEqual(m.status, .end)
  }

  // (c) 失败自动重试 2 次（共 3 次请求）后进入 error
  func testErrorRetriesTwiceThenErrorState() async {
    let service = FakeCommentService { _ in
      throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "网络错误"])
    }
    let m = model(service)
    await m.load()
    XCTAssertEqual(service.calls.count, 3)
    XCTAssertEqual(m.status, .error)
    XCTAssertTrue(m.comments.isEmpty)
  }

  // (d) “取消请求”不重试
  func testCancelErrorNoRetry() async {
    let service = FakeCommentService { _ in
      throw NSError(domain: "test", code: 2, userInfo: [NSLocalizedDescriptionKey: "取消请求"])
    }
    let m = model(service)
    await m.load()
    XCTAssertEqual(service.calls.count, 1)
    XCTAssertNotEqual(m.status, .error)
  }

  // (e) loadMore 请求 page+1
  func testLoadMoreIncrementsPage() async {
    let service = FakeCommentService { page in
      self.page([self.comment("c\(page)")], page: page, hasMore: true)
    }
    let m = model(service)
    await m.load()
    await m.loadMore()
    XCTAssertEqual(service.calls.map(\.page), [1, 2])
    XCTAssertEqual(m.comments.map(\.id), ["c1", "c2"])
    XCTAssertEqual(m.status, .idle)
  }

  // (f) 下拉刷新重置 page=1 并替换列表
  func testRefreshResetsPageAndReplaces() async {
    let service = FakeCommentService { page in
      self.page([self.comment("c\(page)")], page: page, hasMore: true)
    }
    let m = model(service)
    await m.load()
    await m.loadMore()
    XCTAssertEqual(m.comments.count, 2)

    service.handler = { _ in self.page([self.comment("n1")], total: 3, hasMore: true) }
    await m.refresh()
    XCTAssertEqual(m.comments.map(\.id), ["n1"])
    XCTAssertEqual(m.total, 3)
    XCTAssertEqual(service.calls.last?.page, 1)

    await m.loadMore()
    XCTAssertEqual(service.calls.last?.page, 2)
  }

  // end 状态不再 loadMore；error 页脚点击重试
  func testEndBlocksLoadMoreAndErrorFooterRetries() async {
    let service = FakeCommentService { _ in self.page([self.comment("c1")], hasMore: false) }
    let m = model(service)
    await m.load()
    await m.loadMore()
    XCTAssertEqual(service.calls.count, 1)

    let failing = FakeCommentService { _ in
      throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "boom"])
    }
    let m2 = model(failing)
    await m2.load()
    XCTAssertEqual(m2.status, .error)
    failing.handler = { _ in self.page([self.comment("r1")], hasMore: false) }
    await m2.loadMore()
    XCTAssertEqual(m2.comments.map(\.id), ["r1"])
    XCTAssertEqual(m2.status, .end)
  }

  // hot 标志透传
  func testHotFlagPassedThrough() async {
    let service = FakeCommentService { _ in self.page([], hasMore: false) }
    let m = model(service, hot: false)
    await m.load()
    XCTAssertEqual(service.calls.first?.hot, false)
  }
}
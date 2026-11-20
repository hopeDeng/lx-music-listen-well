import Foundation

/// 评论数据供给协议（OnlineSourceService 已具备同签名方法，直接 conform）。
protocol CommentProviding {
  func comments(
    source: String,
    song: MusicInfo,
    page: Int,
    limit: Int,
    hot: Bool
  ) async throws -> OnlineCommentPage
}

extension OnlineSourceService: CommentProviding {}

/// 单个评论分页状态机（对照 Android CommentHot/CommentNew.tsx + utils.ts）：
/// loading/refreshing/end/error/idle；page 从 1 起、limit 15；
/// 失败自动重试 ≤2 次（“取消请求”不重试）；追加按 id 去重；
/// hasMore == false → end；刷新重置 page 1 并替换列表。
@MainActor
final class CommentPageModel: ObservableObject {
  enum Status: Equatable {
    case idle, loading, refreshing, end, error
  }

  @Published private(set) var comments: [OnlineComment] = []
  @Published private(set) var status: Status = .idle
  @Published private(set) var total = 0

  let song: MusicInfo
  let hot: Bool
  private let service: CommentProviding
  private let limit = 15
  private var page = 1
  private var isLoading = false
  private var isEnd = false
  private var hasLoaded = false

  init(song: MusicInfo, hot: Bool, service: CommentProviding) {
    self.song = song
    self.hot = hot
    self.service = service
  }

  /// 首次进入页面加载（幂等，供 .task 重复触发）。
  func load() async {
    guard !hasLoaded else { return }
    hasLoaded = true
    page = 1
    total = 0
    isEnd = false
    comments = []
    status = .loading
    await fetch(page: 1, replace: true)
  }

  /// 上拉加载下一页 / error 页脚点击重试（对照 handleListLoadMore）。
  func loadMore() async {
    guard !isLoading, !isEnd else { return }
    let nextPage = comments.isEmpty ? 1 : page + 1
    status = .loading
    await fetch(page: nextPage, replace: false)
  }

  /// 下拉刷新（对照 handleListRefresh）：重置 page 1 并替换。
  func refresh() async {
    guard !isLoading else { return }
    status = .refreshing
    await fetch(page: 1, replace: true)
  }

  // MARK: - Private

  private func fetch(page requestedPage: Int, replace: Bool) async {
    isLoading = true
    defer { isLoading = false }
    do {
      let result = try await fetchWithRetry(page: requestedPage)
      page = result.page
      total = result.total
      isEnd = !result.hasMore
      if replace {
        comments = dedupe(result.comments, against: [])
      } else {
        comments = dedupe(result.comments, against: comments)
      }
      status = isEnd ? .end : .idle
    } catch {
      // “取消请求”：对照 Android，不置 error、保留原列表与状态。
      if error.localizedDescription.contains("取消请求") { return }
      status = .error
    }
  }

  /// 对照 utils.ts getHotComment/getNewComment：retryNum > 2 抛出；取消请求立即抛出。
  private func fetchWithRetry(page: Int) async throws -> OnlineCommentPage {
    var retryNum = 0
    while true {
      do {
        return try await service.comments(
          source: song.source, song: song, page: page, limit: limit, hot: hot
        )
      } catch {
        if error.localizedDescription.contains("取消请求") || retryNum >= 2 {
          throw error
        }
        retryNum += 1
      }
    }
  }

  /// 对照 utils.ts filterList：按 id 去重（保留先出现者）。
  private func dedupe(_ incoming: [OnlineComment], against existing: [OnlineComment]) -> [OnlineComment] {
    var seen = Set(existing.map(\.id))
    var result = existing
    for comment in incoming where !seen.contains(comment.id) {
      seen.insert(comment.id)
      result.append(comment)
    }
    return result
  }
}
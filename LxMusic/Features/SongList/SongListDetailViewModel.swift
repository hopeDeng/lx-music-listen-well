import Foundation

@MainActor
final class SongListDetailViewModel: ObservableObject {
  @Published private(set) var songs: [OnlineSong] = []
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var total = 0
  @Published private(set) var info: OnlineSongListInfo?
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published var errorMessage: String?

  private let service: OnlineSongListProviding
  let source: String
  let id: String

  /// OnlineListView footer 状态（对照 Android MusicList 的 setStatus）
  var listStatus: OnlineListLoadStatus {
    if isLoading || isLoadingMore { return .loading }
    if errorMessage != nil { return .error }
    if !songs.isEmpty && page >= allPage { return .end }
    return .idle
  }

  /// 详情是否加载完成（对照 Android ActionBar 以 info.name 判定可操作）
  var hasDetail: Bool {
    !(info?.name ?? "").isEmpty
  }

  init(service: OnlineSongListProviding, source: String, id: String) {
    self.service = service
    self.source = source
    self.id = id
  }

  func load() async {
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    do {
      let result = try await service.songListDetail(
        source: source, id: id, page: 1, limit: 1000
      )
      songs = result.list
      page = 1
      allPage = result.allPage
      total = result.total
      info = result.info
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func loadMore() async {
    guard page < allPage, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    errorMessage = nil
    do {
      let next = page + 1
      let result = try await service.songListDetail(
        source: source, id: id, page: next, limit: 1000
      )
      songs += result.list
      page = next
      allPage = result.allPage
      total = max(total, result.total)
      if info == nil { info = result.info }
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  /// 下拉刷新：回到第 1 页整单替换（对照 Android handleRefresh）
  func refresh() async {
    await load()
  }

  /// 拉取全量歌曲（收藏整单用，对照 Android getListDetailAll）。
  /// 已加载到最后一页时直接返回当前列表。
  func loadAllSongs() async throws -> [OnlineSong] {
    if !songs.isEmpty && page >= allPage { return songs }
    var all: [OnlineSong] = []
    var currentPage = 1
    var maxPage = 1
    repeat {
      let result = try await service.songListDetail(
        source: source, id: id, page: currentPage, limit: 1000
      )
      all += result.list
      maxPage = max(result.allPage, 1)
      if info == nil { info = result.info }
      currentPage += 1
    } while currentPage <= maxPage
    return all
  }
}

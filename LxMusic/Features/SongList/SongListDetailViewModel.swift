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
}

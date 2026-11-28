import Foundation

@MainActor
final class BoardDetailViewModel: ObservableObject {
  @Published private(set) var songs: [OnlineSong] = []
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published var errorMessage: String?

  private let service: OnlineBoardProviding
  let source: String
  let bangid: String

  init(service: OnlineBoardProviding, source: String, bangid: String) {
    self.service = service
    self.source = source
    self.bangid = bangid
  }

  var listStatus: OnlineListLoadStatus {
    if isLoading || isLoadingMore { return .loading }
    if errorMessage != nil { return .error }
    if !songs.isEmpty && page >= allPage { return .end }
    return .idle
  }

  func load() async {
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    do {
      let result = try await service.boardSongs(
        source: source, bangid: bangid, page: 1, limit: 30
      )
      songs = result.list
      page = 1
      allPage = result.allPage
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
      let result = try await service.boardSongs(
        source: source, bangid: bangid, page: next, limit: 30
      )
      songs += result.list
      page = next
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}

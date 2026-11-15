import Foundation

@MainActor
final class SongListCategoryViewModel: ObservableObject {
  @Published private(set) var tags: [OnlineTag] = []
  @Published private(set) var lists: [OnlineSongList] = []
  @Published private(set) var selectedTagId: String?
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published var errorMessage: String?

  let service: OnlineSongListProviding
  let source: String
  private let sortId = "hot"

  init(service: OnlineSongListProviding, source: String) {
    self.service = service
    self.source = source
  }

  func load() async {
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    do {
      tags = try await service.songListTags(source: source)
      guard let first = tags.first else { return }
      selectedTagId = first.id
      await loadFirstPage(tagId: first.id)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func selectTag(_ tag: OnlineTag) async {
    guard tag.id != selectedTagId else { return }
    selectedTagId = tag.id
    lists = []
    page = 1
    allPage = 1
    await loadFirstPage(tagId: tag.id)
  }

  func loadMore() async {
    guard let tagId = selectedTagId, page < allPage, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = page + 1
      let result = try await service.songListByTag(
        source: source, sortId: sortId, tagId: tagId, page: next, limit: 20
      )
      lists += result.list
      page = next
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  private func loadFirstPage(tagId: String) async {
    do {
      let result = try await service.songListByTag(
        source: source, sortId: sortId, tagId: tagId, page: 1, limit: 20
      )
      lists = result.list
      page = 1
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}

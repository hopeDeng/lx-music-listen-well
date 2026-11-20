import Foundation

@MainActor
final class SearchViewModel: ObservableObject {
  enum Mode: String, CaseIterable, Identifiable {
    case song = "歌曲"
    case songList = "歌单"
    var id: String { rawValue }
  }

  struct Platform: Identifiable, Equatable {
    let id: String
    let name: String
  }

  static let platforms: [Platform] = [
    Platform(id: "all", name: "全部"),
    Platform(id: "kw", name: "酷我"),
    Platform(id: "kg", name: "酷狗"),
    Platform(id: "tx", name: "QQ"),
    Platform(id: "wy", name: "网易"),
    Platform(id: "mg", name: "咪咕"),
  ]

  @Published var keyword = ""
  @Published var source = "all"
  @Published var mode: Mode = .song
  @Published private(set) var songs: [OnlineSong] = []
  @Published private(set) var songLists: [OnlineSongList] = []
  @Published private(set) var suggestions: [String] = []
  @Published private(set) var hotKeywords: [String] = []
  @Published private(set) var history: [String] = []
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var didSearch = false
  @Published var errorMessage: String?

  private let service: OnlineSearching
  private let historyStore: SearchHistoryStore
  private let tipDebounce: TimeInterval
  private var tipTask: Task<Void, Never>?

  init(
    service: OnlineSearching,
    historyStore: SearchHistoryStore = SearchHistoryStore(),
    tipDebounce: TimeInterval = 0.3
  ) {
    self.service = service
    self.historyStore = historyStore
    self.tipDebounce = tipDebounce
    history = historyStore.load()
  }

  func loadInitial() async {
    history = historyStore.load()
    do {
      hotKeywords = try await service.hotSearch(source: "kw")
    } catch {
      hotKeywords = []
    }
  }

  func selectSource(_ source: String) async {
    guard source != self.source else { return }
    self.source = source
    requestSuggestions()
    guard didSearch else { return }
    await search()
  }

  func selectMode(_ mode: Mode) async {
    guard mode != self.mode else { return }
    self.mode = mode
    guard didSearch else { return }
    await search()
  }

  func requestSuggestions() {
    tipTask?.cancel()
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard source == "kw", mode == .song, !text.isEmpty else {
      suggestions = []
      return
    }
    tipTask = Task { [weak self] in
      guard let self else { return }
      try? await Task.sleep(nanoseconds: UInt64(tipDebounce * 1_000_000_000))
      guard !Task.isCancelled else { return }
      let items = (try? await service.tipSearch(keyword: text)) ?? []
      guard !Task.isCancelled else { return }
      suggestions = items
    }
  }

  func search() async {
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    keyword = text
    suggestions = []
    errorMessage = nil
    didSearch = true
    page = 1
    allPage = 1
    songs = []
    songLists = []
    historyStore.add(text)
    history = historyStore.load()

    switch mode {
    case .songList:
      await searchSongLists(text: text)
    case .song:
      isLoading = true
      if source == "all" {
        await searchAll(text: text)
      } else {
        do {
          let result = try await service.search(
            source: source, text: text, page: 1, limit: 30
          )
          songs = result.list
          allPage = result.allPage
        } catch {
          errorMessage = error.localizedDescription
        }
      }
      isLoading = false
    }
  }

  func loadMore() async {
    guard mode == .song, source != "all", page < allPage, !isLoadingMore else { return }
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = page + 1
      let result = try await service.search(
        source: source, text: text, page: next, limit: 30
      )
      songs += result.list
      page = next
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func selectKeyword(_ text: String) async {
    keyword = text
    suggestions = []
    await search()
  }

  func reset() {
    keyword = ""
    suggestions = []
    songs = []
    songLists = []
    didSearch = false
    page = 1
    allPage = 1
    errorMessage = nil
  }

  func prepare(query: String) {
    reset()
    source = "all"
    mode = .song
    keyword = query
  }

  func prepareSongList() {
    reset()
    source = "all"
    mode = .songList
  }

  func clearHistory() {
    historyStore.clear()
    history = []
  }

  private func searchAll(text: String) async {
    let platforms = Self.platforms.map(\.id).filter { $0 != "all" }
    let results = await withTaskGroup(
      of: (Int, Result<OnlineSearchResult, Error>).self
    ) { group in
      for (index, platform) in platforms.enumerated() {
        group.addTask { [service] in
          do {
            let result = try await service.search(
              source: platform, text: text, page: 1, limit: 30
            )
            return (index, .success(result))
          } catch {
            return (index, .failure(error))
          }
        }
      }
      var collected: [(Int, Result<OnlineSearchResult, Error>)] = []
      for await item in group {
        collected.append(item)
      }
      return collected.sorted { $0.0 < $1.0 }.map(\.1)
    }

    var merged: [OnlineSong] = []
    var firstError: Error?
    for result in results {
      switch result {
      case .success(let value):
        merged += value.list
      case .failure(let error):
        if firstError == nil { firstError = error }
      }
    }
    songs = merged
    allPage = 1
    if merged.isEmpty, let firstError {
      errorMessage = firstError.localizedDescription
    }
  }

  private func searchSongLists(text: String) async {
    isLoading = true
    defer { isLoading = false }
    let platforms = source == "all"
      ? Self.platforms.map(\.id).filter { $0 != "all" }
      : [source]

    var merged: [OnlineSongList] = []
    var firstError: Error?
    for platform in platforms {
      do {
        let result = try await service.songListSearch(
          source: platform, text: text, page: 1, limit: 20
        )
        merged += result.list
      } catch {
        if firstError == nil { firstError = error }
      }
    }
    songLists = merged
    allPage = 1
    if merged.isEmpty, let firstError {
      errorMessage = firstError.localizedDescription
    }
  }
}

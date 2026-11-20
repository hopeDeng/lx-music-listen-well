import Foundation

@MainActor
final class HomeViewModel: ObservableObject {
  @Published private(set) var featured: [OnlineSongList] = []
  @Published private(set) var boards: [OnlineBoard] = []
  @Published private(set) var boardSongs: [String: [OnlineSong]] = [:]
  @Published private(set) var isLoading = false
  @Published private(set) var didLoad = false
  @Published var errorMessage: String?

  static let supportedSources = ["kw", "kg", "tx", "wy", "mg"]

  private let songListService: OnlineSongListProviding
  private let boardService: OnlineBoardProviding
  private(set) var source = "kw"

  init(songListService: OnlineSongListProviding, boardService: OnlineBoardProviding) {
    self.songListService = songListService
    self.boardService = boardService
  }

  func updateSource(_ value: String) async {
    let resolved = Self.resolveSource(value)
    guard resolved != source else { return }
    source = resolved
    didLoad = false
    boardSongs = [:]
    await reload()
  }

  static func resolveSource(_ value: String) -> String {
    let normalized = value
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
    return supportedSources.contains(normalized) ? normalized : "kw"
  }

  var previewBoards: [OnlineBoard] {
    Array(boards.prefix(3))
  }

  var moreLists: [OnlineSongList] {
    Array(featured.dropFirst(5))
  }

  var roamingSongs: [OnlineSong] {
    boards.flatMap { boardSongs[$0.id] ?? [] }
  }

  func songs(for board: OnlineBoard) -> [OnlineSong] {
    boardSongs[board.id] ?? []
  }

  func songs(for list: OnlineSongList) -> [OnlineSong] {
    boardSongs[list.id] ?? []
  }

  func loadIfNeeded() async {
    guard !didLoad, !isLoading else { return }
    await reload()
  }

  func reload() async {
    guard !isLoading else { return }
    isLoading = true
    defer {
      isLoading = false
      didLoad = true
    }
    errorMessage = nil

    let boardsTask = Task { [boardService, source] () -> OnlineBoardListResult? in
      try? await boardService.boards(source: source)
    }
    let listsTask = Task { [songListService, source] () -> OnlineSongListResult? in
      try? await songListService.songListByTag(
        source: source, sortId: "hot", tagId: "", page: 1, limit: 18
      )
    }

    let boardResult = await boardsTask.value
    let listResult = await listsTask.value

    if let boardResult {
      boards = boardResult.list
    }
    if let listResult {
      featured = listResult.list
    }

    if boardResult == nil && listResult == nil {
      errorMessage = "发现内容加载失败，请检查网络或音源设置"
    }

    await loadPreviewSongs()
  }

  private func loadPreviewSongs() async {
    let targets = Array(boards.prefix(3))
    guard !targets.isEmpty else { return }
    await withTaskGroup(of: (String, [OnlineSong]).self) { group in
      for board in targets {
        group.addTask { [boardService, source] in
          let result = try? await boardService.boardSongs(
            source: source, bangid: board.bangid, page: 1, limit: 30
          )
          return (board.id, result?.list ?? [])
        }
      }
      for await (id, songs) in group {
        boardSongs[id] = songs
      }
    }
  }
}

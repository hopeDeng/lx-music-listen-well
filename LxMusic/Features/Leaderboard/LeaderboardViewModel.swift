import Foundation

/// 排行榜状态，复刻 Android `screens/Home/Views/Leaderboard/Vertical`（index/MusicList）
/// 与 `store/leaderboard` + `core/leaderboard`（boards 按源缓存、listDetail limit 30）。
/// 持久化复刻 `utils/data` 的 `@leaderboard_setting`（source/boardId），
/// 默认 source=kw、boardId=kw__16（热歌榜，对照 DEFAULT_SETTING.leaderboard）。
/// boardId 采用 Android 榜单 id 格式 `{source}__{bangid}`（iOS OnlineBoard.id 为 `{source}-{bangid}`）。
@MainActor
final class LeaderboardViewModel: ObservableObject {
  @Published private(set) var source = "kw"
  @Published private(set) var boardId = "kw__16"
  @Published private(set) var boards: [OnlineBoard] = []
  @Published private(set) var songs: [OnlineSong] = []
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published private(set) var isRefreshing = false
  @Published private(set) var loadFailed = false
  @Published var errorMessage: String?

  static let sources = ["kw", "kg", "tx", "wy", "mg"]
  /// 持久化键（对照 storageDataPrefix.leaderboardSetting）
  static let settingKey = "@leaderboard_setting"
  /// 每页条数（对照 store/leaderboard listDetailInfo.limit = 30）
  static let pageLimit = 30

  let service: OnlineBoardProviding
  private let defaults: UserDefaults
  private var cache: [String: OnlineBoardListResult] = [:]
  private var didActivate = false
  private var didLoadSongs = false

  init(service: OnlineBoardProviding, defaults: UserDefaults = .standard) {
    self.service = service
    self.defaults = defaults
  }

  /// Android 榜单 id（`{source}__{bangid}`，如 kw__16）
  static func androidId(_ board: OnlineBoard) -> String {
    "\(board.source)__\(board.bangid)"
  }

  /// 当前选中榜单（boards 未加载时为 nil）
  var activeBoard: OnlineBoard? {
    boards.first { Self.androidId($0) == boardId }
  }

  var activeBoardName: String { activeBoard?.name ?? "" }

  /// 当前 bangid：优先取选中榜单，否则从 boardId 后缀解析（boards 加载失败仍可拉歌曲）
  var currentBangid: String {
    activeBoard?.bangid ?? (boardId.components(separatedBy: "__").last ?? "")
  }

  /// footer 分页状态（对照 OnlineList Status：loading/end/error/idle）
  var listStatus: OnlineListLoadStatus {
    if isLoading || isLoadingMore { return .loading }
    if isRefreshing { return .idle }
    if loadFailed { return .error }
    if didLoadSongs && page >= allPage { return .end }
    return .idle
  }

  // MARK: - 入口

  /// 排行榜入口（对照 Vertical index 挂载：恢复持久化 source/boardId → 拉榜单 → 拉歌曲）。
  func activate() async {
    guard !didActivate else { return }
    didActivate = true
    restoreSetting()
    await loadBoards(source: source)
    // 持久化榜单不在列表时回退该源首榜（对照 setList(list, boardId) 的选中逻辑）
    if activeBoard == nil, let first = boards.first {
      boardId = Self.androidId(first)
    }
    saveSetting()
    await reloadSongs()
  }

  /// 旧入口（保留兼容既有测试）：仅加载当前源榜单列表。
  func load() async {
    await loadBoards(source: source)
  }

  // MARK: - HeaderBar / 抽屉交互

  /// 切换音源（对照 onSourceChange：拉该源榜单并自动选首榜，持久化 + 重载歌曲）
  func selectSource(_ id: String) async {
    guard id != source, Self.sources.contains(id) else { return }
    source = id
    boards = []
    await loadBoards(source: id)
    if let first = boards.first {
      boardId = Self.androidId(first)
    }
    saveSetting()
    await reloadSongs()
  }

  /// 切换榜单（对照 onBoundChange：重载歌曲 + 保存设置；抽屉由视图关闭）
  func selectBoard(_ board: OnlineBoard) async {
    let id = Self.androidId(board)
    guard id != boardId else { return }
    boardId = id
    saveSetting()
    await reloadSongs()
  }

  // MARK: - 分页（对照 MusicList handleRefresh/handleLoadMore）

  /// 下拉刷新：page=1 替换列表
  func refresh() async {
    guard !isLoading, !isLoadingMore, !isRefreshing, !currentBangid.isEmpty else { return }
    isRefreshing = true
    defer { isRefreshing = false }
    do {
      let result = try await service.boardSongs(
        source: source, bangid: currentBangid, page: 1, limit: Self.pageLimit
      )
      songs = result.list
      page = 1
      allPage = result.allPage
      didLoadSongs = true
      loadFailed = false
    } catch {
      loadFailed = true
      errorMessage = error.localizedDescription
    }
  }

  /// 加载下一页：列表空时重试第 1 页，否则 page+1 追加
  func loadMore() async {
    guard !isLoadingMore, !isLoading, !isRefreshing, !currentBangid.isEmpty else { return }
    if songs.isEmpty {
      guard loadFailed || !didLoadSongs else { return }
      isLoadingMore = true
      defer { isLoadingMore = false }
      await loadFirstPage()
      return
    }
    guard page < allPage else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = page + 1
      let result = try await service.boardSongs(
        source: source, bangid: currentBangid, page: next, limit: Self.pageLimit
      )
      songs += result.list
      page = next
      allPage = result.allPage
      loadFailed = false
    } catch {
      loadFailed = true
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - 抽屉长按菜单（对照 listAction.ts handlePlay/handleCollect）

  /// 播放榜单：当前榜且已加载→直接用已加载列表；否则拉第 1 页
  /// （Android setTempList+后台全量优化记 Backlog S5）
  func songsForPlay(_ board: OnlineBoard) async throws -> [OnlineSong] {
    if Self.androidId(board) == boardId, !songs.isEmpty {
      return songs
    }
    let result = try await service.boardSongs(
      source: board.source, bangid: board.bangid, page: 1, limit: Self.pageLimit
    )
    return result.list
  }

  /// 收藏榜单：拉全量（对照 getListDetailAll）
  func loadAllSongs(for board: OnlineBoard) async throws -> [OnlineSong] {
    if Self.androidId(board) == boardId, didLoadSongs, page >= allPage, !songs.isEmpty {
      return songs
    }
    var all: [OnlineSong] = []
    var page = 1
    var allPage = 1
    repeat {
      let result = try await service.boardSongs(
        source: board.source, bangid: board.bangid, page: page, limit: Self.pageLimit
      )
      all += result.list
      allPage = result.allPage
      page += 1
    } while page <= allPage
    return all
  }

  // MARK: - Private

  private func loadBoards(source: String) async {
    if let cached = cache[source] {
      boards = cached.list
      errorMessage = nil
      return
    }
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    do {
      let result = try await service.boards(source: source)
      cache[source] = result
      guard source == self.source else { return }
      boards = result.list
    } catch {
      guard source == self.source else { return }
      errorMessage = error.localizedDescription
    }
  }

  private func reloadSongs() async {
    songs = []
    page = 1
    allPage = 1
    didLoadSongs = false
    loadFailed = false
    errorMessage = nil
    guard !currentBangid.isEmpty else { return }
    isLoading = true
    defer { isLoading = false }
    await loadFirstPage()
  }

  private func loadFirstPage() async {
    do {
      let result = try await service.boardSongs(
        source: source, bangid: currentBangid, page: 1, limit: Self.pageLimit
      )
      songs = result.list
      page = 1
      allPage = result.allPage
      didLoadSongs = true
      loadFailed = false
    } catch {
      loadFailed = true
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - 持久化（对照 getLeaderboardSetting/saveLeaderboardSetting）

  private func saveSetting() {
    defaults.set([
      "source": source,
      "boardId": boardId,
    ] as [String: String], forKey: Self.settingKey)
  }

  private func restoreSetting() {
    guard let dict = defaults.dictionary(forKey: Self.settingKey) as? [String: String] else { return }
    if let savedSource = dict["source"], Self.sources.contains(savedSource) {
      source = savedSource
    }
    if let savedBoard = dict["boardId"], !savedBoard.isEmpty {
      boardId = savedBoard
    }
  }
}
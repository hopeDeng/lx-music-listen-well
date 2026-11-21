import Foundation

/// 歌单广场状态，复刻 Android `screens/Home/Views/SongList`（Content/HeaderBar/TagList）
/// 与 `store/songlist` + `core/songlist`（sortList 按源、tags 分组、listInfo limit 30）。
/// 持久化复刻 `utils/data` 的 `@songist_setting`（source/sortId/tagId/tagName）。
@MainActor
final class SongListCategoryViewModel: ObservableObject {
  /// 排序项（对照 SortInfo：id 为请求参数，tid 用于 i18n 键 songlist_{tid}）
  struct SortInfo: Identifiable, Equatable {
    let id: String
    let tid: String
  }

  /// 分类分组（对照 TagInfoTypeItem：name 为分组标题，空则不显示标题）
  struct TagGroup: Identifiable, Equatable {
    let name: String
    var tags: [OnlineTag]
    var id: String { name.isEmpty ? "__ungrouped__" : name }
  }

  /// 广场支持音源（SDK 内含 songList 的源，与搜索/排行榜一致）
  static let sourceIds = ["kw", "kg", "tx", "wy", "mg"]
  /// 每页条数（对照 core/songlist LIST_LOAD_LIMIT = 30）
  static let pageLimit = 30
  /// 持久化键（对照 storageDataPrefix.songListSetting，保留原拼写）
  static let settingKey = "@songist_setting"

  /// 各源排序列表（对照 musicSdk 各源 songList.sortList）
  static func sortList(for source: String) -> [SortInfo] {
    switch source {
    case "kw":
      return [SortInfo(id: "new", tid: "new"), SortInfo(id: "hot", tid: "hot")]
    case "kg":
      return [
        SortInfo(id: "5", tid: "recommend"),
        SortInfo(id: "6", tid: "hot"),
        SortInfo(id: "7", tid: "new"),
        SortInfo(id: "3", tid: "hot_collect"),
        SortInfo(id: "8", tid: "rise"),
      ]
    case "tx":
      return [
        SortInfo(id: "-1", tid: "recommend"),
        SortInfo(id: "3", tid: "hot"),
        SortInfo(id: "2", tid: "new"),
      ]
    case "wy":
      return [SortInfo(id: "hot", tid: "hot")]
    case "mg":
      return [SortInfo(id: "15127315", tid: "recommend")]
    default:
      return [SortInfo(id: "hot", tid: "hot")]
    }
  }

  @Published private(set) var source: String
  @Published private(set) var sortId: String
  @Published private(set) var tags: [OnlineTag] = []
  @Published private(set) var hotTags: [OnlineTag] = []
  @Published private(set) var tagGroups: [TagGroup] = []
  @Published private(set) var lists: [OnlineSongList] = []
  @Published private(set) var selectedTagId: String?
  @Published private(set) var selectedTagName = ""
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published private(set) var isRefreshing = false
  @Published private(set) var loadFailed = false
  @Published var errorMessage: String?

  let service: OnlineSongListProviding
  private let defaults: UserDefaults
  private var didActivate = false
  private var didLoad = false

  init(
    service: OnlineSongListProviding,
    source: String,
    defaults: UserDefaults = .standard
  ) {
    self.service = service
    self.source = source
    self.defaults = defaults
    sortId = Self.sortList(for: source).first?.id ?? "hot"
  }

  var sorts: [SortInfo] { Self.sortList(for: source) }

  /// footer 分页状态（对照 Songlist/List Status：loading/end/error/idle）
  var listStatus: OnlineListLoadStatus {
    if isLoading || isLoadingMore { return .loading }
    if isRefreshing { return .idle }
    if loadFailed { return .error }
    if didLoad && page >= allPage { return .end }
    return .idle
  }

  // MARK: - 入口

  /// 广场入口（对照 Content 挂载：恢复持久化 source/sortId/tagId 后加载标签与首页）。
  func activate() async {
    guard !didActivate else { return }
    didActivate = true
    restoreSetting()
    if selectedTagId == nil {
      selectedTagId = ""
      selectedTagName = ""
    }
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    loadFailed = false
    await loadTags()
    await loadFirstPage(tagId: selectedTagId ?? "")
  }

  /// 旧入口（保留兼容既有测试）：固定 hot 排序 + 服务返回的首个分类。
  func load() async {
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    sortId = "hot"
    do {
      let info = try await service.songListTags(source: source)
      tags = info.tags
      hotTags = info.hotTag
      rebuildTagGroups()
      guard let first = tags.first else { return }
      selectedTagId = first.id
      selectedTagName = first.name
      await loadFirstPage(tagId: first.id)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - HeaderBar 交互

  /// 切换排序（对照 handleSortChange：持久化 + 重载第 1 页）
  func selectSort(_ id: String) async {
    guard id != sortId else { return }
    sortId = id
    saveSetting()
    isLoading = true
    defer { isLoading = false }
    await reloadList()
  }

  /// 切换分类（对照 handleTagChange：持久化 + 重载第 1 页；抽屉点选后由视图关闭抽屉）
  func selectTag(name: String, id: String) async {
    guard id != (selectedTagId ?? "") else { return }
    selectedTagId = id
    selectedTagName = name
    saveSetting()
    isLoading = true
    defer { isLoading = false }
    await reloadList()
  }

  func selectTag(_ tag: OnlineTag) async {
    await selectTag(name: tag.name, id: tag.id)
  }

  /// 切换音源（对照 handleSourceChange：分类重置默认、排序重置该源首项并持久化）
  func selectSource(_ id: String) async {
    guard id != source, Self.sourceIds.contains(id) else { return }
    source = id
    sortId = Self.sortList(for: id).first?.id ?? "hot"
    selectedTagId = ""
    selectedTagName = ""
    tags = []
    hotTags = []
    tagGroups = []
    saveSetting()
    isLoading = true
    defer { isLoading = false }
    await loadTags()
    await reloadList()
  }

  // MARK: - 分页

  /// 下拉刷新（对照 handleRefresh：page=1 替换列表）
  func refresh() async {
    guard !isLoading, !isLoadingMore, !isRefreshing else { return }
    isRefreshing = true
    defer { isRefreshing = false }
    do {
      let result = try await service.songListByTag(
        source: source, sortId: sortId, tagId: selectedTagId ?? "",
        page: 1, limit: Self.pageLimit
      )
      lists = result.list
      page = 1
      allPage = result.allPage
      didLoad = true
      loadFailed = false
    } catch {
      loadFailed = true
      errorMessage = error.localizedDescription
    }
  }

  /// 加载下一页（对照 handleLoadMore：列表空时重试第 1 页，否则 page+1 追加）
  func loadMore() async {
    guard !isLoadingMore, !isLoading, !isRefreshing else { return }
    let tagId = selectedTagId ?? ""
    if lists.isEmpty {
      guard loadFailed || !didLoad else { return }
      isLoadingMore = true
      defer { isLoadingMore = false }
      await loadFirstPage(tagId: tagId)
      return
    }
    guard page < allPage else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = page + 1
      let result = try await service.songListByTag(
        source: source, sortId: sortId, tagId: tagId,
        page: next, limit: Self.pageLimit
      )
      lists += result.list
      page = next
      allPage = result.allPage
      loadFailed = false
    } catch {
      loadFailed = true
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - Private

  private func reloadList() async {
    lists = []
    page = 1
    allPage = 1
    didLoad = false
    loadFailed = false
    errorMessage = nil
    await loadFirstPage(tagId: selectedTagId ?? "")
  }

  private func loadFirstPage(tagId: String) async {
    do {
      let result = try await service.songListByTag(
        source: source, sortId: sortId, tagId: tagId,
        page: 1, limit: Self.pageLimit
      )
      lists = result.list
      page = 1
      allPage = result.allPage
      didLoad = true
      loadFailed = false
    } catch {
      loadFailed = true
      errorMessage = error.localizedDescription
    }
  }

  private func loadTags() async {
    do {
      let info = try await service.songListTags(source: source)
      tags = info.tags
      hotTags = info.hotTag
    } catch {
      tags = []
      hotTags = []
    }
    rebuildTagGroups()
  }

  /// 分组顺序对齐 M/TagList/List.tsx:36-49：热门（可选）→ 按 parent_name 分组。
  private func rebuildTagGroups() {
    var groups: [TagGroup] = []
    var indexByName: [String: Int] = [:]
    if !hotTags.isEmpty {
      groups.append(TagGroup(name: "__hot__", tags: hotTags))
      indexByName["__hot__"] = 0
    }
    for tag in tags {
      let parent = tag.raw["parent_name"]?.stringValue ?? ""
      if let index = indexByName[parent] {
        groups[index].tags.append(tag)
      } else {
        indexByName[parent] = groups.count
        groups.append(TagGroup(name: parent, tags: [tag]))
      }
    }
    tagGroups = groups
  }

  // MARK: - 持久化（对照 getSongListSetting/saveSongListSetting）

  private func saveSetting() {
    defaults.set([
      "source": source,
      "sortId": sortId,
      "tagId": selectedTagId ?? "",
      "tagName": selectedTagName,
    ] as [String: String], forKey: Self.settingKey)
  }

  private func restoreSetting() {
    guard let dict = defaults.dictionary(forKey: Self.settingKey) as? [String: String],
          let savedSource = dict["source"], Self.sourceIds.contains(savedSource) else { return }
    source = savedSource
    let sorts = Self.sortList(for: savedSource)
    let savedSort = dict["sortId"] ?? ""
    sortId = sorts.contains(where: { $0.id == savedSort })
      ? savedSort
      : (sorts.first?.id ?? "hot")
    selectedTagId = dict["tagId"] ?? ""
    selectedTagName = dict["tagName"] ?? ""
  }
}
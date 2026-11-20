import Foundation

/// .lxmc 导入/导出逻辑（从 ListManageMenu 抽取，可单测；S4-T5）。
/// 对照 Android `Mylist/MyList/ListMenu.tsx` handleImportList：
/// - .part 同 id 已存在 → 返回 conflict，由 UI 决策覆盖（replaceSongs+rename）
///   或新建副本（id+"__"+时间戳）
/// - .all 直接 merge；love 内部 id "loved" ↔ Android "love" 双向映射
@MainActor
enum LxmcImporter {
  enum ImportOutcome: Equatable {
    case imported
    case conflict(LxmcList)
  }

  /// Android "love" → iOS "loved"
  static func mappedListID(_ id: String) -> String {
    id == "love" ? UserLibraryStore.loveID : id
  }

  /// iOS "loved" → Android "love"
  static func exportListID(_ id: String) -> String {
    id == UserLibraryStore.loveID ? "love" : id
  }

  /// 导入 .lxmc 数据（gzip 或明文 JSON，见 LxmcCodec.decode）。
  /// default/love 的本地化名称由调用方传入（UI 用 i18n，测试用固定名）。
  @discardableResult
  static func importData(
    _ data: Data,
    into library: UserLibraryStore,
    defaultName: String = "试听列表",
    loveName: String = "我的收藏"
  ) throws -> ImportOutcome {
    switch try LxmcCodec.decode(data) {
    case .part(let list):
      let id = mappedListID(list.id)
      if library.playlist(id: id) != nil {
        return .conflict(list)
      }
      library.merge(UserLibrarySnapshot(playlists: [
        playlist(from: list, defaultName: defaultName, loveName: loveName),
      ]))
      return .imported
    case .all(let lists):
      library.merge(UserLibrarySnapshot(playlists: lists.map {
        playlist(from: $0, defaultName: defaultName, loveName: loveName)
      }))
      return .imported
    }
  }

  /// 冲突覆盖：整单替换歌曲；default/love 保留本地名称
  static func overwrite(_ list: LxmcList, in library: UserLibraryStore) {
    let id = mappedListID(list.id)
    library.replaceSongs(in: id, with: list.list)
    if id != UserLibraryStore.defaultID, id != UserLibraryStore.loveID {
      library.rename(id, to: list.name)
    }
  }

  /// 冲突新建副本：id+"__"+时间戳（timestamp 可注入便于测试）
  static func copy(
    _ list: LxmcList,
    into library: UserLibraryStore,
    timestamp: Int = Int(Date().timeIntervalSince1970)
  ) {
    let newID = list.id + "__" + String(timestamp)
    let copy = UserPlaylist(
      id: newID,
      name: list.name,
      songs: list.list,
      source: list.source,
      sourceListId: list.sourceListId
    )
    library.merge(UserLibrarySnapshot(playlists: [copy]))
  }

  /// LxmcList → UserPlaylist（love/default 用本地名称，love 置 isLoved）
  static func playlist(
    from list: LxmcList,
    defaultName: String,
    loveName: String
  ) -> UserPlaylist {
    let id = mappedListID(list.id)
    if id == UserLibraryStore.loveID {
      return UserPlaylist(id: id, name: loveName, songs: list.list, isLoved: true)
    }
    if id == UserLibraryStore.defaultID {
      return UserPlaylist(id: id, name: defaultName, songs: list.list)
    }
    return UserPlaylist(
      id: id,
      name: list.name,
      songs: list.list,
      source: list.source,
      sourceListId: list.sourceListId
    )
  }

  /// UserPlaylist → LxmcList（loved → "love"；default/love 用本地化名称）
  static func lxmcList(
    from playlist: UserPlaylist,
    defaultName: String,
    loveName: String
  ) -> LxmcList {
    let name: String
    switch playlist.id {
    case UserLibraryStore.defaultID: name = defaultName
    case UserLibraryStore.loveID: name = loveName
    default: name = playlist.name
    }
    return LxmcList(
      id: exportListID(playlist.id),
      name: name,
      source: playlist.source,
      sourceListId: playlist.sourceListId,
      locationUpdateTime: nil,
      list: playlist.songs
    )
  }
}
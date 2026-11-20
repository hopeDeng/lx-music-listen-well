import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 列表管理菜单，复刻 Android `Mylist/MyList/ListMenu.tsx:89`：
/// 新建 / 重命名 / 排序 / 去重 / 导入 / 导出 / 删除；default/love/temp 禁改名/删除。
/// 关联本地文件夹（SAF）与列表同步（syncSourceList）暂不显示，记 Backlog。
/// 导入导出走 LxmcCodec；love 内部 id "loved" 导出时映射为 Android "love"。
struct ListManageMenu: View {
  let listID: String
  @ObservedObject var playback: PlaybackController
  /// 当前列表被删除时通知父视图回退 activeList
  var onDeleted: () -> Void = {}

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  @State private var showCreate = false
  @State private var showRename = false
  @State private var showSort = false
  @State private var showImportPicker = false
  @State private var showDeleteConfirm = false
  @State private var showDedupeConfirm = false
  @State private var showNoDuplicate = false
  @State private var dedupeGroupCount = 0
  @State private var importConflict: LxmcList?
  @State private var importMessage: String?
  @State private var exportURL: URL?

  private var isSpecial: Bool {
    listID == UserLibraryStore.defaultID
      || listID == UserLibraryStore.loveID
      || listID == UserLibraryStore.tempID
  }
  private var isTemp: Bool { listID == UserLibraryStore.tempID }

  private var playlist: UserPlaylist? { library.playlist(id: listID) }

  private var listName: String {
    switch listID {
    case UserLibraryStore.defaultID: return i18n.t("list_name_default")
    case UserLibraryStore.loveID: return i18n.t("list_name_love")
    case UserLibraryStore.tempID: return i18n.t("list_name_temp")
    default: return playlist?.name ?? ""
    }
  }

  private var songs: [MusicInfo] {
    isTemp ? playback.queue : (playlist?.songs ?? [])
  }

  var body: some View {
    NavigationView {
      ScrollView(showsIndicators: false) {
        VStack(spacing: 0) {
          menuItem(title: i18n.t("list_create")) { showCreate = true }
          menuItem(title: i18n.t("list_rename"), disabled: isSpecial) { showRename = true }
          // temp 为播放队列，无持久化排序/去重 API，置灰（对照 Android 可操作 temp，iOS 裁定禁用）
          menuItem(title: i18n.t("list_sort"), disabled: isTemp) { showSort = true }
          menuItem(title: i18n.t("lists__duplicate"), disabled: isTemp) { checkDuplicates() }
          menuItem(title: i18n.t("list_import")) { showImportPicker = true }
          menuItem(title: i18n.t("list_export")) { exportPart() }
          menuItem(title: "导出全部") { exportAll() } // i18n 缺列表级“导出全部”键，暂用中文
          menuItem(title: i18n.t("list_remove"), disabled: isSpecial, destructive: true) {
            showDeleteConfirm = true
          }
          Spacer(minLength: 0)
        }
        .padding(.top, 8)
      }
      .navigationTitle(listName)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("cancel")) { dismiss() }
        }
      }
    }
    .navigationViewStyle(.stack)
    .presentationDetents([.medium, .large])
    // MARK: 新建 / 重命名
    .sheet(isPresented: $showCreate) {
      PlaylistNameSheet(title: i18n.t("list_create"), commitTitle: i18n.t("confirm")) { name in
        library.createPlaylist(name: name)
      }
    }
    .sheet(isPresented: $showRename) {
      PlaylistNameSheet(
        title: i18n.t("list_rename_title"),
        initialName: listName,
        commitTitle: i18n.t("confirm")
      ) { name in
        library.rename(listID, to: name)
      }
    }
    // MARK: 排序
    .sheet(isPresented: $showSort) {
      ListSortSheet(listName: listName) { field, direction in
        library.sortList(id: listID, field: field, direction: direction)
      }
    }
    // MARK: 去重确认
    .alert(i18n.t("lists__duplicate"), isPresented: $showDedupeConfirm) {
      Button(i18n.t("cancel"), role: .cancel) {}
      Button(i18n.t("confirm")) {
        library.dedupe(id: listID, keepFirst: true)
      }
    } message: {
      Text("发现 \(dedupeGroupCount) 组重复歌曲，每组保留第一首，移除其余歌曲？")
    }
    .alert(i18n.t("lists__duplicate"), isPresented: $showNoDuplicate) {
      Button(i18n.t("ok"), role: .cancel) {}
    } message: {
      Text("没有发现重复歌曲")
    }
    // MARK: 导入
    .sheet(isPresented: $showImportPicker) {
      LxmcImportPicker(
        onPick: { url in
          showImportPicker = false
          handleImport(url)
        },
        onCancel: { showImportPicker = false }
      )
    }
    .alert(i18n.t("list_import"), isPresented: Binding(
      get: { importConflict != nil },
      set: { if !$0 { importConflict = nil } }
    )) {
      Button(i18n.t("list_import_part_button_confirm")) {
        if let list = importConflict { overwriteImport(list) }
        importConflict = nil
      }
      Button("新建副本") { // i18n 缺键，暂用中文
        if let list = importConflict { copyImport(list) }
        importConflict = nil
      }
      Button(i18n.t("list_import_part_button_cancel"), role: .cancel) {
        importConflict = nil
      }
    } message: {
      Text(i18n.t("list_import_part_confirm", [
        "importName": importConflict?.name ?? "",
        "localName": localName(for: Self.mappedListID(importConflict?.id ?? "")),
      ]))
    }
    .alert(i18n.t("list_import"), isPresented: Binding(
      get: { importMessage != nil },
      set: { if !$0 { importMessage = nil } }
    )) {
      Button(i18n.t("ok"), role: .cancel) { importMessage = nil }
    } message: {
      Text(importMessage ?? "")
    }
    // MARK: 导出分享
    .sheet(isPresented: Binding(
      get: { exportURL != nil },
      set: { if !$0 { exportURL = nil } }
    )) {
      if let exportURL {
        ShareSheet(items: [exportURL])
      }
    }
    // MARK: 删除确认
    .alert(i18n.t("list_remove"), isPresented: $showDeleteConfirm) {
      Button(i18n.t("cancel"), role: .cancel) {}
      Button(i18n.t("list_remove_tip_button"), role: .destructive) {
        library.delete(listID)
        onDeleted()
        dismiss()
      }
    } message: {
      Text(i18n.t("list_remove_tip", ["name": listName]))
    }
  }

  // MARK: - 菜单行

  private func menuItem(
    title: String,
    disabled: Bool = false,
    destructive: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 15))
        .foregroundColor(themeManager.color(
          disabled ? "c-450" : (destructive ? "c-error" : "c-font"),
          fallback: themeManager.color("c-font")
        ))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .frame(height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(disabled)
  }

  // MARK: - 去重

  private func checkDuplicates() {
    let groups = ListOrganize.duplicateGroups(songs)
    if groups.isEmpty {
      showNoDuplicate = true
    } else {
      dedupeGroupCount = groups.count
      showDedupeConfirm = true
    }
  }

  // MARK: - 导入（对照 Android handleImportList：同 id 覆盖或 id+"__"+ts 新建）

  private func handleImport(_ url: URL) {
    do {
      let data = try Data(contentsOf: url)
      switch try LxmcCodec.decode(data) {
      case .part(let list):
        let id = Self.mappedListID(list.id)
        if library.playlist(id: id) != nil {
          importConflict = list
        } else {
          library.merge(UserLibrarySnapshot(playlists: [playlist(from: list)]))
          importMessage = i18n.t("setting_backup_part_import_list_tip_success")
        }
      case .all(let lists):
        library.merge(UserLibrarySnapshot(playlists: lists.map { playlist(from: $0) }))
        importMessage = i18n.t("setting_backup_part_import_list_tip_success")
      }
    } catch {
      importMessage = i18n.t("list_import_tip__failed")
    }
  }

  private func overwriteImport(_ list: LxmcList) {
    let id = Self.mappedListID(list.id)
    library.replaceSongs(in: id, with: list.list)
    if id != UserLibraryStore.defaultID, id != UserLibraryStore.loveID {
      library.rename(id, to: list.name)
    }
  }

  private func copyImport(_ list: LxmcList) {
    let newID = list.id + "__" + String(Int(Date().timeIntervalSince1970))
    let copy = UserPlaylist(
      id: newID,
      name: list.name,
      songs: list.list,
      source: list.source,
      sourceListId: list.sourceListId
    )
    library.merge(UserLibrarySnapshot(playlists: [copy]))
  }

  /// Android "love" ↔ iOS "loved"
  static func mappedListID(_ id: String) -> String {
    id == "love" ? UserLibraryStore.loveID : id
  }

  private func playlist(from list: LxmcList) -> UserPlaylist {
    let id = Self.mappedListID(list.id)
    if id == UserLibraryStore.loveID {
      return UserPlaylist(id: id, name: i18n.t("list_name_love"), songs: list.list, isLoved: true)
    }
    if id == UserLibraryStore.defaultID {
      return UserPlaylist(id: id, name: i18n.t("list_name_default"), songs: list.list)
    }
    return UserPlaylist(
      id: id,
      name: list.name,
      songs: list.list,
      source: list.source,
      sourceListId: list.sourceListId
    )
  }

  private func localName(for id: String) -> String {
    switch id {
    case UserLibraryStore.defaultID: return i18n.t("list_name_default")
    case UserLibraryStore.loveID: return i18n.t("list_name_love")
    default: return library.playlist(id: id)?.name ?? ""
    }
  }

  // MARK: - 导出（love → "love" 映射；写临时文件后分享）

  private func exportPart() {
    let list = LxmcList(
      id: exportID(for: listID),
      name: listName,
      source: playlist?.source,
      sourceListId: playlist?.sourceListId,
      locationUpdateTime: nil,
      list: songs
    )
    do {
      try export(data: LxmcCodec.encodePart(list), filename: "\(listName).lxmc")
    } catch {
      importMessage = i18n.t("setting_backup_part_export_list_tip_failed")
    }
  }

  private func exportAll() {
    let lists = [library.defaultList, library.loveList] + library.userPlaylists
    do {
      try export(
        data: LxmcCodec.encodeAll(lists.map { lxmcList(from: $0) }),
        filename: "lx-music-lists.lxmc"
      )
    } catch {
      importMessage = i18n.t("setting_backup_part_export_list_tip_failed")
    }
  }

  private func exportID(for id: String) -> String {
    id == UserLibraryStore.loveID ? "love" : id
  }

  private func lxmcList(from playlist: UserPlaylist) -> LxmcList {
    let name: String
    switch playlist.id {
    case UserLibraryStore.defaultID: name = i18n.t("list_name_default")
    case UserLibraryStore.loveID: name = i18n.t("list_name_love")
    default: name = playlist.name
    }
    return LxmcList(
      id: exportID(for: playlist.id),
      name: name,
      source: playlist.source,
      sourceListId: playlist.sourceListId,
      locationUpdateTime: nil,
      list: playlist.songs
    )
  }

  private func export(data: Data, filename: String) throws {
    let sanitized = filename.replacingOccurrences(of: "[/:]", with: "_", options: .regularExpression)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(sanitized)
    try data.write(to: url, options: .atomic)
    exportURL = url
  }
}

// MARK: - 排序弹窗（对照 MyList/ListMusicSort.tsx：字段 × 方向，random 无字段）

private struct ListSortSheet: View {
  let listName: String
  var onSort: (SortField, SortDirection) -> Void

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  @State private var field: SortField?
  @State private var direction: SortDirection?

  private let fields: [(SortField, String)] = [
    (.name, "list_sort_modal_by_name"),
    (.singer, "list_sort_modal_by_singer"),
    (.album, "list_sort_modal_by_album"),
    (.time, "list_sort_modal_by_time"),
    (.source, "list_sort_modal_by_source"),
  ]
  private let directions: [(SortDirection, String)] = [
    (.up, "list_sort_modal_by_up"),
    (.down, "list_sort_modal_by_down"),
    (.random, "list_sort_modal_by_random"),
  ]

  private var canConfirm: Bool {
    direction != nil && (direction == .random || field != nil)
  }

  var body: some View {
    NavigationView {
      ScrollView(showsIndicators: false) {
        VStack(alignment: .leading, spacing: 18) {
          Text(listName)
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(themeManager.color("c-font"))
            .frame(maxWidth: .infinity)

          section(title: i18n.t("list_sort_modal_by_field")) {
            ForEach(Array(fields.enumerated()), id: \.offset) { _, item in
              checkRow(
                title: i18n.t(item.1),
                active: field == item.0,
                disabled: direction == .random
              ) {
                field = item.0
              }
            }
          }

          section(title: i18n.t("list_sort_modal_by_type")) {
            ForEach(Array(directions.enumerated()), id: \.offset) { _, item in
              checkRow(title: i18n.t(item.1), active: direction == item.0) {
                direction = item.0
                if item.0 == .random { field = nil }
              }
            }
          }
        }
        .padding(20)
      }
      .navigationTitle(i18n.t("list_sort"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("cancel")) { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(i18n.t("confirm")) {
            if let direction {
              onSort(field ?? .name, direction)
            }
            dismiss()
          }
          .disabled(!canConfirm)
        }
      }
    }
    .navigationViewStyle(.stack)
    .presentationDetents([.medium, .large])
  }

  private func section<Content: View>(
    title: String,
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.system(size: 13))
        .foregroundColor(themeManager.color("c-font-label"))
      content()
    }
  }

  private func checkRow(
    title: String,
    active: Bool,
    disabled: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: active ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 15))
          .foregroundColor(themeManager.color(active ? "c-primary" : "c-450"))
        Text(title)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color(disabled ? "c-450" : "c-font"))
        Spacer(minLength: 0)
      }
      .frame(height: 32)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(disabled)
  }
}

// MARK: - .lxmc 文件选择器（UIDocumentPickerViewController forOpeningContentTypes: [.data, .json]）

private struct LxmcImportPicker: UIViewControllerRepresentable {
  let onPick: (URL) -> Void
  let onCancel: () -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(onPick: onPick, onCancel: onCancel)
  }

  func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data, .json], asCopy: true)
    picker.allowsMultipleSelection = false
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

  final class Coordinator: NSObject, UIDocumentPickerDelegate {
    let onPick: (URL) -> Void
    let onCancel: () -> Void

    init(onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
      self.onPick = onPick
      self.onCancel = onCancel
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
      if let url = urls.first { onPick(url) }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
      onCancel()
    }
  }
}
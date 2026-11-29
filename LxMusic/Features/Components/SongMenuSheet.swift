import SwiftUI
import UIKit

enum AddToPlaylistCommit {
  static func execute(
    infos: [MusicInfo],
    selectedIDs: Set<String>,
    validTargetIDs: [String],
    isMove: Bool,
    sourceListID: String?,
    tempID: String,
    locationType: String?,
    add: ([MusicInfo], [String], String?) -> Void,
    move: ([MusicInfo], String, [String], String) -> Void,
    removeFromQueue: (MusicInfo) -> Void,
    appendToQueue: ([MusicInfo]) -> Void = { _ in }
  ) -> Bool {
    let ids = validTargetIDs.filter { selectedIDs.contains($0) }
    guard !ids.isEmpty else { return false }
    if isMove {
      if sourceListID == tempID {
        add(infos, ids, locationType)
        for info in infos { removeFromQueue(info) }
      } else if let sourceListID {
        move(infos, sourceListID, ids, locationType ?? "top")
      }
    } else {
      add(infos, ids, nil)
      if ids.contains(tempID) {
        appendToQueue(infos)
      }
    }
    return true
  }
}

/// 歌曲 ⋮ 菜单。
/// - 在线上下文（listID == nil）：复刻 Android `OnlineList/ListMenu.tsx` 的 7 项：
///   播放 / 稍后播放 / 添加到... / 分享歌曲 / 歌曲详情页 / 清理缓存(置灰) / 不喜欢；
///   多选 → 批量稍后播放 / 批量添加到...。
/// - 我的列表上下文（listID != nil，S4-T4）：复刻 Android `Mylist/MusicList/ListMenu.tsx`：
///   播放 / 下一曲播放 / 收藏到 / 移动到 / 调整位置 / 换源 / 复制歌名 / 源详情 / 从列表删除 / 不喜欢；
///   多选 → 批量播放 / 批量收藏到 / 批量移动到 / 批量删除（确认弹窗含数量）。
///   temp 列表：删除走播放队列；移动到/调整位置不适用（队列非持久化列表，Backlog）。
///   编辑元数据(local) / 清缓存不显示（Backlog S6）。
struct SongMenuSheet: View {
  /// 点击 ⋮ 的歌曲
  let song: OnlineSong
  /// 多选模式下已选歌曲（空 = 单曲菜单）
  var selectedSongs: [OnlineSong] = []
  @ObservedObject var playback: PlaybackController
  /// 我的列表上下文列表 id（nil = 在线版菜单）
  var listID: String? = nil
  /// 批量动作完成后回调（退出多选等）
  var onFinished: () -> Void = {}

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var dislike: DislikeStore
  @EnvironmentObject private var settings: LxSettings
  @Environment(\.dismiss) private var dismiss

  @State private var showAddPicker = false
  @State private var showShare = false
  @State private var showMovePicker = false
  @State private var showPosition = false
  @State private var showToggleSource = false
  @State private var didToggleSource = false
  @State private var showRemoveConfirm = false
  @State private var pendingRemoval: [OnlineSong] = []
  @State private var showDislikeConfirm = false
  @State private var showDislikeAdded = false
  @State private var showShareCopied = false

  private var isBatch: Bool { !selectedSongs.isEmpty }
  private var targetSongs: [OnlineSong] { isBatch ? selectedSongs : [song] }

  var body: some View {
    VStack(spacing: 0) {
      if let listID {
        myListMenu(listID: listID)
      } else if isBatch {
        // 批量稍后播放：倒序 playNext 以保持列表顺序（每次插入到当前曲之后）
        menuItem(title: "批量稍后播放") { // i18n 缺批量键，暂用中文
          for target in selectedSongs.reversed() {
            playback.playNext(MusicInfo(onlineSong: target))
          }
          onFinished()
          dismiss()
        }
        menuItem(title: "批量添加到...") { // i18n 缺批量键，暂用中文
          showAddPicker = true
        }
      } else {
        let info = MusicInfo(onlineSong: song)
        menuItem(title: i18n.t("play")) {
          playback.playSingle(info)
          dismiss()
        }
        menuItem(title: i18n.t("play_later")) {
          playback.playNext(info)
          onFinished()
          dismiss()
        }
        menuItem(title: i18n.t("add_to")) {
          showAddPicker = true
        }
        menuItem(title: i18n.t("copy_name")) {
          performShare()
        }
        menuItem(title: i18n.t("music_source_detail")) {
          if let url = song.detailPageURL() {
            UIApplication.shared.open(url)
          }
          dismiss()
        }
        // S2 置灰：清理缓存（Backlog S6）；不喜欢 S7 启用
        menuItem(title: i18n.t("list_remove_cache"), disabled: true) {}
        menuItem(title: i18n.t("dislike"), disabled: dislike.hasDislike(info)) {
          showDislikeConfirm = true
        }
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.top, 12)
    .lxPresentationDetents([LxDetent.height(menuHeight)] as Set<LxDetent>)
    .lxPresentationDragIndicator(true)
    .sheet(isPresented: $showAddPicker) {
      AddToPlaylistSheet(songs: targetSongs) {
        onFinished()
        dismiss()
      }
    }
    .sheet(isPresented: $showShare) {
      ShareSheet(items: [shareText])
    }
    .sheet(isPresented: $showMovePicker) {
      AddToPlaylistSheet(
        songs: targetSongs,
        isMove: true,
        sourceListID: listID,
        playback: playback
      ) {
        onFinished()
        dismiss()
      }
    }
    .sheet(isPresented: $showPosition, onDismiss: { dismiss() }) {
      MusicPositionSheet(song: song, listID: listID ?? UserLibraryStore.defaultID)
    }
    .sheet(isPresented: $showToggleSource, onDismiss: {
      if didToggleSource {
        onFinished()
        dismiss()
      }
    }) {
      MusicToggleSourceSheet(
        song: song,
        listID: listID ?? UserLibraryStore.defaultID,
        playback: playback
      ) {
        didToggleSource = true
      }
    }
    .confirmationDialog(removeTip, isPresented: $showRemoveConfirm, titleVisibility: .visible) {
      Button(i18n.t("list_remove_tip_button"), role: .destructive) {
        performRemove()
      }
      Button(i18n.t("cancel"), role: .cancel) {}
    }
    .alert(i18n.t("dislike"), isPresented: $showDislikeConfirm) {
      Button(i18n.t("cancel"), role: .cancel) {}
      Button(i18n.t("confirm"), role: .destructive) {
        confirmDislike()
      }
    } message: {
      Text(dislikeTip)
    }
    // toast 设施缺失：沿用 OtherSettingsGroup 的 alert 提示模式（Backlog toast）
    .alert(i18n.t("lists_dislike_music_add_tip"), isPresented: $showDislikeAdded) {
      Button(i18n.t("ok"), role: .cancel) { dismiss() }
    }
    .alert(i18n.t("copy_name_tip"), isPresented: $showShareCopied) {
      Button(i18n.t("ok"), role: .cancel) { dismiss() }
    }
  }

  // MARK: - 我的列表菜单（对照 Mylist/MusicList/ListMenu.tsx）

  @ViewBuilder
  private func myListMenu(listID: String) -> some View {
    if isBatch {
      menuItem(title: "批量播放") { // i18n 缺批量键，暂用中文
        playback.play(queue: selectedSongs.map(MusicInfo.init(onlineSong:)), startingAt: 0)
        onFinished()
        dismiss()
      }
      menuItem(title: "批量收藏到...") { // i18n 缺批量键，暂用中文
        showAddPicker = true
      }
      if listID != UserLibraryStore.tempID {
        menuItem(title: "批量移动到...") { // i18n 缺批量键，暂用中文
          showMovePicker = true
        }
      }
      menuItem(title: "批量删除") { // i18n 缺批量键，暂用中文
        pendingRemoval = selectedSongs
        showRemoveConfirm = true
      }
    } else {
      let info = MusicInfo(onlineSong: song)
      menuItem(title: i18n.t("play")) {
        playback.playSingle(info)
        dismiss()
      }
      menuItem(title: i18n.t("play_later")) {
        playback.playNext(info)
        onFinished()
        dismiss()
      }
      menuItem(title: i18n.t("add_to")) {
        showAddPicker = true
      }
      if listID != UserLibraryStore.tempID {
        menuItem(title: i18n.t("move_to")) {
          showMovePicker = true
        }
        menuItem(title: i18n.t("change_position")) {
          showPosition = true
        }
      }
      menuItem(title: i18n.t("toggle_source")) {
        showToggleSource = true
      }
      menuItem(title: "复制歌名") { // i18n copy_name 文案为“分享歌曲”，我的列表复制动作用中文
        UIPasteboard.general.string = "\(song.name) - \(song.singer)"
        dismiss()
      }
      menuItem(title: i18n.t("music_source_detail")) {
        if let url = song.detailPageURL() {
          UIApplication.shared.open(url)
        }
        dismiss()
      }
      menuItem(title: i18n.t("delete")) {
        pendingRemoval = [song]
        showRemoveConfirm = true
      }
      menuItem(title: i18n.t("dislike"), disabled: dislike.hasDislike(info)) {
        showDislikeConfirm = true
      }
    }
  }

  private var shareText: String {
    let format = settings.string("download.fileName")
    let title = format
      .replacingOccurrences(of: "歌手", with: song.singer)
      .replacingOccurrences(of: "歌名", with: song.name)
    let detail = song.detailPageURL().map(\.absoluteString) ?? ""
    return detail.isEmpty ? title : "\(title)\n\(detail)"
  }

  private func performShare() {
    if settings.string("common.shareType") == "clipboard" {
      UIPasteboard.general.string = shareText
      showShareCopied = true
    } else {
      showShare = true
    }
  }

  private var menuHeight: CGFloat {
    guard let listID else { return isBatch ? 160 : 404 }
    let count: Int
    if listID == UserLibraryStore.tempID {
      count = isBatch ? 3 : 8
    } else {
      count = isBatch ? 4 : 10
    }
    return CGFloat(count) * 44 + 24
  }

  // MARK: - 从列表删除（love=取消收藏；temp=移出播放队列）

  private var removeTip: String {
    if pendingRemoval.count > 1 {
      return i18n.t("list_remove_music_multi_tip", ["num": "\(pendingRemoval.count)"])
    }
    return i18n.t("list_remove_tip", ["name": pendingRemoval.first?.name ?? song.name])
  }

  private func performRemove() {
    let targets = pendingRemoval
    pendingRemoval = []
    if listID == UserLibraryStore.tempID {
      // 倒序移除避免下标偏移
      let indices = targets
        .compactMap { target in
          playback.queue.firstIndex { $0.id == target.id && $0.source == target.source }
        }
        .sorted(by: >)
      for index in indices {
        playback.removeFromQueue(at: index)
      }
    } else if listID == UserLibraryStore.loveID {
      for target in targets {
        let info = MusicInfo(onlineSong: target)
        if library.isLoved(info) {
          library.toggleLove(info)
        }
      }
    } else if let listID {
      for target in targets {
        library.remove(MusicInfo(onlineSong: target), from: listID)
      }
    }
    onFinished()
    dismiss()
  }

  // MARK: - 不喜欢（对照 OnlineList/ListMenu.tsx dislike：确认→add→当前曲则切歌）

  private var dislikeTip: String {
    if song.singer.isEmpty {
      return i18n.t("lists_dislike_music_tip", ["name": song.name])
    }
    return i18n.t("lists_dislike_music_singer_tip", ["name": song.name, "singer": song.singer])
  }

  private func confirmDislike() {
    let info = MusicInfo(onlineSong: song)
    dislike.add(name: info.name, singer: info.singer)
    if playback.current?.id == info.id {
      playback.playNext(manual: true)
    }
    // 确认 alert 关闭后再弹「已添加」，避免同视图双 alert 竞争
    DispatchQueue.main.async { showDislikeAdded = true }
  }

  private func menuItem(title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 15))
        .foregroundColor(themeManager.color(disabled ? "c-450" : "c-font"))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .frame(height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(disabled)
  }
}

/// “添加到.../移动到...”列表选择 sheet。
/// - 添加模式：收藏（toggleLove，仅未收藏时添加）+ 用户歌单（add），
///   标题复刻 Android MusicAddModal / MusicMultiAddModal 文案。
/// - 移动模式（S4-T4）：收藏 + 试听列表 + 用户歌单（排除源列表），
///   store.move 按设置 list.addMusicLocationType 插入；temp 源走队列移除 + add。
struct AddToPlaylistSheet: View {
  let songs: [OnlineSong]
  var isMove = false
  var sourceListID: String? = nil
  var playback: PlaybackController? = nil
  var onAdded: () -> Void = {}

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings
  @Environment(\.dismiss) private var dismiss

  @State private var multiSelect = MultiSelectModel()
  @State private var selectedTargetIDs: Set<String> = []
  @State private var showCreate = false

  private struct PlaylistTarget {
    let id: String
    let name: String
    let symbol: String
  }

  private var infos: [MusicInfo] { songs.map(MusicInfo.init(onlineSong:)) }

  private var targets: [PlaylistTarget] {
    if isMove { return moveTargets }
    var result = [PlaylistTarget(id: UserLibraryStore.tempID, name: "播放队列", symbol: "music.note.list")]
    result += [PlaylistTarget(id: UserLibraryStore.loveID, name: library.loveList.name, symbol: "heart.fill")]
    result += library.userPlaylists.map {
      PlaylistTarget(id: $0.id, name: $0.name, symbol: "music.note.list")
    }
    return result
  }

  private var moveTargets: [PlaylistTarget] {
    var result = [
      PlaylistTarget(id: UserLibraryStore.loveID, name: library.loveList.name, symbol: "heart.fill"),
      PlaylistTarget(id: UserLibraryStore.defaultID, name: library.defaultList.name, symbol: "music.note.list"),
    ]
    result += library.userPlaylists.map {
      PlaylistTarget(id: $0.id, name: $0.name, symbol: "music.note.list")
    }
    if let sourceListID {
      result.removeAll { $0.id == sourceListID }
    }
    return result
  }

  private var selectionBinding: Binding<MultiSelectModel> {
    Binding(
      get: {
        var model = multiSelect
        model.selected = multiSelectIndices(of: selectedTargetIDs, in: targets.map(\.id))
        return model
      },
      set: { model in
        multiSelect.anchor = model.anchor
        multiSelect.rangeMode = model.rangeMode
        selectedTargetIDs = multiSelectValues(at: model.selected, in: targets.map(\.id))
      }
    )
  }

  private var title: String {
    if songs.count > 1 {
      return i18n.t(isMove ? "list_multi_add_title_first_move" : "list_multi_add_title_first_add")
        + " \(songs.count) "
        + i18n.t("list_multi_add_title_last")
    }
    return i18n.t(isMove ? "move_to" : "add_to")
  }

  var body: some View {
    NavigationView {
      List {
        ForEach(targets, id: \.id) { target in
          playlistRow(
            name: target.name,
            symbol: target.symbol,
            selected: selectedTargetIDs.contains(target.id),
            added: infos.allSatisfy { isAdded($0, to: target.id) }
          ) {
            tapTarget(target)
          }
        }
        if !isMove {
          createPlaylistRow
        }
      }
      .listStyle(.plain)
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .safeAreaInset(edge: .bottom) {
        MultipleModeBar(model: selectionBinding, count: targets.count)
      }
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("done")) { commitSelection() }
        }
      }
    }
    .lxPresentationDetents([.medium, .large] as Set<LxDetent>)
    .sheet(isPresented: $showCreate) {
      PlaylistNameSheet(
        title: i18n.t("list_create"),
        commitTitle: i18n.t("confirm")
      ) { name in
        let playlist = library.createPlaylist(name: name)
        if let index = targets.firstIndex(where: { $0.id == playlist.id }) {
          var model = selectionBinding.wrappedValue
          model.selected.insert(index)
          model.anchor = index
          selectionBinding.wrappedValue = model
        }
      }
    }
  }

  @ViewBuilder
  private var createPlaylistRow: some View {
    Button { showCreate = true } label: {
      HStack(spacing: 10) {
        Image(systemName: "plus.circle")
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-primary"))
        Text(i18n.t("list_create"))
          .font(.system(size: 15))
          .foregroundColor(themeManager.color("c-font"))
        Spacer()
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func isAdded(_ info: MusicInfo, to targetID: String) -> Bool {
    if targetID == UserLibraryStore.tempID {
      return playback?.queue.contains { $0.id == info.id && $0.source == info.source } ?? false
    }
    if targetID == UserLibraryStore.loveID {
      return library.isLoved(info)
    }
    return library.contains(info, in: targetID)
  }

  private func tapTarget(_ target: PlaylistTarget) {
    guard let index = targets.firstIndex(where: { $0.id == target.id }) else { return }
    var model = selectionBinding.wrappedValue
    model.tap(index)
    selectionBinding.wrappedValue = model
  }

  private func commitSelection() {
    guard !selectedTargetIDs.isEmpty else {
      dismiss()
      return
    }
    let submitted = AddToPlaylistCommit.execute(
      infos: infos,
      selectedIDs: selectedTargetIDs,
      validTargetIDs: targets.map(\.id),
      isMove: isMove,
      sourceListID: sourceListID,
      tempID: UserLibraryStore.tempID,
      locationType: settings.string("list.addMusicLocationType"),
      add: { songs, ids, locationType in
        if let locationType {
          library.add(songs, to: ids, locationType: locationType)
        } else {
          library.add(songs, to: ids)
        }
      },
      move: { songs, sourceID, ids, locationType in
        library.move(songs, from: sourceID, to: ids, locationType: locationType)
      },
      removeFromQueue: { info in
        guard let index = playback?.queue.firstIndex(where: { $0.id == info.id && $0.source == info.source }) else {
          return
        }
        playback?.removeFromQueue(at: index)
      },
      appendToQueue: { songs in
        playback?.appendToQueue(songs)
      }
    )
    guard submitted else {
      dismiss()
      return
    }
    finish()
  }

  private func playlistRow(
    name: String,
    symbol: String,
    selected: Bool,
    added: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 10) {
        Image(systemName: symbol)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-primary"))
        Text(name)
          .font(.system(size: 15))
          .foregroundColor(themeManager.color("c-font"))
        Spacer()
        if selected {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 13))
            .foregroundColor(themeManager.color("c-primary"))
        } else if added {
          Image(systemName: "checkmark")
            .font(.system(size: 13))
            .foregroundColor(themeManager.color("c-450"))
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func finish() {
    onAdded()
    dismiss()
  }
}

// MARK: - Previews

#Preview {
  let container = PreviewContainer.make()
  return SongMenuSheet(song: previewSong("s1", "晴天", "周杰伦"), playback: container.playback)
    .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  return AddToPlaylistSheet(songs: [previewSong("s1", "晴天", "周杰伦")])
    .previewEnvironment(container)
}
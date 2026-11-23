import SwiftUI

/// 换源弹窗，复刻 Android `Mylist/MusicList/MusicToggleModal.tsx` + `listAction.handleToggleSource`：
/// - 打开时 TaskGroup 并发搜 kw/kg/tx/wy/mg 各 25 条，关键词 = 歌名 + 歌手
/// - 顶部源 Tab：结果数 / 加载中 / 失败（点击失败 Tab 重试该源）
/// - 候选列表按 ToggleSourceMatcher 排序；行显示歌名/歌手·专辑/时长/音质徽章
/// - 点击行试听（playSingle）；首次试听前快照原队列，取消关闭时恢复（确认换源则不恢复）
/// - 底部 旧曲 → 新曲 对比 + 确认换源：上下文列表删旧插新保持原位
///   （重复曲先弹确认，对照 music_toggle__duplicate_tip），并同步替换播放队列对应项
///   （正在播放该曲时重新加载播放）。temp 列表直接替换队列项。
struct MusicToggleSourceSheet: View {
  let song: OnlineSong
  let listID: String
  @ObservedObject var playback: PlaybackController
  var onToggled: () -> Void = {}

  @Environment(\.onlineSourceService) private var service
  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings

  private enum SourceState: Equatable {
    case loading
    case loaded([OnlineSong])
    case failed
  }

  @State private var states: [String: SourceState] = [:]
  @State private var activeSource = ToggleSourceMatcher.sourceOrder[0]
  @State private var selected: OnlineSong?
  /// 首次试听前的队列快照（取消时恢复，避免试听破坏原队列）
  @State private var savedQueue: [MusicInfo]?
  @State private var savedIndex: Int?
  @State private var confirmed = false
  @State private var showDuplicateConfirm = false

  private var keyword: String {
    "\(song.name) \(song.singer)".trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var sortedCandidates: [OnlineSong] {
    guard case .loaded(let list) = states[activeSource] else { return [] }
    return ToggleSourceMatcher.sorted(target: song, candidates: list)
  }

  private var canConfirm: Bool {
    guard let selected else { return false }
    return !(selected.id == song.id && selected.source == song.source)
  }

  var body: some View {
    NavigationView {
      VStack(spacing: 0) {
        sourceTabs
        candidateList
        bottomBar
      }
      .background(themeManager.color("c-app-background"))
      .navigationTitle(i18n.t("toggle_source"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("cancel")) { dismiss() }
        }
      }
    }
    .lxPresentationDetents([.large] as Set<LxDetent>)
    .task { await loadAll() }
    .onDisappear { restoreQueueIfNeeded() }
    .confirmationDialog(
      i18n.t("music_toggle__duplicate_tip"),
      isPresented: $showDuplicateConfirm,
      titleVisibility: .visible
    ) {
      Button(i18n.t("dialog_confirm")) { performToggle() }
      Button(i18n.t("dialog_cancel"), role: .cancel) {}
    }
  }

  // MARK: - 源 Tab（结果数 / 加载中 / 失败重试）

  private var sourceTabs: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 0) {
        ForEach(ToggleSourceMatcher.sourceOrder, id: \.self) { source in
          Button {
            if states[source] == .failed {
              retry(source)
            } else {
              activeSource = source
            }
          } label: {
            HStack(spacing: 4) {
              Text(sourceName(source))
                .font(.system(size: 14))
                .foregroundColor(themeManager.color(
                  activeSource == source ? "c-primary" : "c-font"
                ))
              switch states[source] {
              case .loading:
                ProgressView()
                  .scaleEffect(0.6)
                  .frame(width: 14, height: 14)
              case .loaded(let list):
                Text("(\(list.count))")
                  .font(.system(size: 11))
                  .foregroundColor(themeManager.color("c-font-label"))
              case .failed:
                Image(systemName: "exclamationmark.arrow.circlepath")
                  .font(.system(size: 11))
                  .foregroundColor(themeManager.color("c-font-label"))
              case nil:
                EmptyView()
              }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) {
              Rectangle()
                .fill(activeSource == source ? themeManager.color("c-primary") : Color.clear)
                .frame(height: 2)
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
    }
    .frame(height: 40)
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 0.5)
    }
  }

  // MARK: - 候选列表

  @ViewBuilder
  private var candidateList: some View {
    switch states[activeSource] {
    case .loading, nil:
      VStack(spacing: 8) {
        ProgressView()
        Text(i18n.t("list_loading"))
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    case .failed:
      Button {
        retry(activeSource)
      } label: {
        Text(i18n.t("list_error"))
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    case .loaded:
      if sortedCandidates.isEmpty {
        Text(i18n.t("no_item"))
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(sortedCandidates, id: \.id) { candidate in
              candidateRow(candidate)
            }
          }
        }
      }
    }
  }

  private func candidateRow(_ candidate: OnlineSong) -> some View {
    let isSelected = selected?.id == candidate.id && selected?.source == candidate.source
    let badge = LxQualityBadge.from(candidate.raw)
    return Button {
      preview(candidate)
    } label: {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(candidate.name)
            .font(.system(size: 15))
            .foregroundColor(themeManager.color("c-font"))
            .lineLimit(1)
          HStack(spacing: 5) {
            if badge != .none {
              Text(badge.text)
                .font(.system(size: 9))
                .foregroundColor(themeManager.color(badge.isSecondary ? "c-badge-secondary" : "c-badge-tertiary"))
                .fixedSize()
            }
            Text(singerText(candidate))
              .font(.system(size: 11))
              .foregroundColor(themeManager.color("c-500"))
              .lineLimit(1)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if let interval = candidate.interval {
          Text(interval)
            .font(.system(size: 12))
            .foregroundColor(themeManager.color("c-250"))
            .fixedSize()
        }
        if isSelected {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 16))
            .foregroundColor(themeManager.color("c-primary"))
        }
      }
      .padding(.horizontal, 15)
      .frame(height: 56)
      .background(isSelected ? themeManager.color("c-primary-background-hover") : Color.clear)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  // MARK: - 底部对比 + 确认换源

  private var bottomBar: some View {
    VStack(spacing: 6) {
      songSummary(song, label: nil)
      if let selected {
        Image(systemName: "arrow.down")
          .font(.system(size: 11))
          .foregroundColor(themeManager.color("c-font-label"))
        songSummary(selected, label: nil)
      }
      Button {
        confirmTapped()
      } label: {
        Text(i18n.t("music_toggle__confirm"))
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-button-font"))
          .frame(maxWidth: .infinity)
          .padding(.vertical, 9)
          .background(themeManager.color("c-button-background"))
          .clipShape(RoundedRectangle(cornerRadius: 4))
          .opacity(canConfirm ? 1 : 0.5)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .disabled(!canConfirm)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .overlay(alignment: .top) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 0.5)
    }
  }

  private func songSummary(_ info: OnlineSong, label: String?) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 6) {
        Text(info.name)
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-font"))
          .lineLimit(1)
        Text(info.source)
          .font(.system(size: 11))
          .foregroundColor(themeManager.color("c-primary"))
        if let interval = info.interval {
          Text(interval)
            .font(.system(size: 11))
            .foregroundColor(themeManager.color("c-primary"))
        }
      }
      Text(singerText(info))
        .font(.system(size: 11))
        .foregroundColor(themeManager.color("c-font-label"))
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  // MARK: - 搜索 / 试听 / 换源

  private func loadAll() async {
    guard let service else {
      for source in ToggleSourceMatcher.sourceOrder { states[source] = .failed }
      return
    }
    for source in ToggleSourceMatcher.sourceOrder { states[source] = .loading }
    let text = keyword
    await withTaskGroup(of: (String, SourceState).self) { group in
      for source in ToggleSourceMatcher.sourceOrder {
        group.addTask {
          do {
            let result = try await service.search(source: source, text: text, page: 1, limit: 25)
            return (source, .loaded(result.list))
          } catch {
            return (source, .failed)
          }
        }
      }
      for await (source, state) in group {
        states[source] = state
      }
    }
  }

  private func retry(_ source: String) {
    guard let service else { return }
    states[source] = .loading
    activeSource = source
    let text = keyword
    Task {
      do {
        let result = try await service.search(source: source, text: text, page: 1, limit: 25)
        states[source] = .loaded(result.list)
      } catch {
        states[source] = .failed
      }
    }
  }

  /// 试听：首次前快照原队列，playSingle 插入播放（对照 Android handlePlay 的临时播放）
  private func preview(_ candidate: OnlineSong) {
    if savedQueue == nil {
      savedQueue = playback.queue
      savedIndex = playback.currentIndex
    }
    selected = candidate
    playback.playSingle(MusicInfo(onlineSong: candidate))
  }

  /// 取消关闭时恢复原队列（确认换源后不恢复）
  private func restoreQueueIfNeeded() {
    guard !confirmed, let saved = savedQueue else { return }
    if saved.isEmpty {
      // 原本无队列：移除试听插入的当前曲并暂停
      if let index = playback.currentIndex {
        playback.removeFromQueue(at: index)
      }
    } else {
      playback.play(queue: saved, startingAt: savedIndex ?? 0)
    }
  }

  private func confirmTapped() {
    guard let selected, canConfirm else { return }
    // 目标列表已存在新曲（非旧曲自身）→ 先确认是否移除重复（对照 Android）
    if listID != UserLibraryStore.tempID,
       let list = library.playlist(id: listID),
       list.songs.contains(where: { $0.id == selected.id && $0.source == selected.source }),
       !(selected.id == song.id && selected.source == song.source) {
      showDuplicateConfirm = true
      return
    }
    performToggle()
  }

  /// 删旧插新保持原位（对照 handleToggleSource），并同步播放队列
  private func performToggle() {
    guard let selected else { return }
    let oldInfo = MusicInfo(onlineSong: song)
    let newInfo = MusicInfo(onlineSong: selected)

    if listID == UserLibraryStore.tempID {
      playback.replaceSong(oldInfo, with: newInfo)
    } else {
      if let list = library.playlist(id: listID),
         let oldIndex = list.songs.firstIndex(where: { $0.id == song.id && $0.source == song.source }) {
        var targetIndex = oldIndex
        if let duplicateIndex = list.songs.firstIndex(where: { $0.id == selected.id && $0.source == selected.source }) {
          library.remove(newInfo, from: listID)
          if duplicateIndex < oldIndex { targetIndex -= 1 }
        }
        library.remove(oldInfo, from: listID)
        library.add(newInfo, to: listID)
        library.updatePosition(id: listID, song: newInfo, toIndex: targetIndex)
      } else {
        library.add(newInfo, to: listID)
      }
      // 队列中若存在旧曲则原位替换；正在播放时 replaceSong 内部重新加载
      playback.replaceSong(oldInfo, with: newInfo)
    }
    confirmed = true
    onToggled()
    dismiss()
  }

  // MARK: - 文案

  private func sourceName(_ id: String) -> String {
    i18n.t("source_\(settings.string("common.sourceNameType"))_\(id)")
  }

  private func singerText(_ info: OnlineSong) -> String {
    if let album = info.albumName, !album.isEmpty {
      return "\(info.singer) · \(album)"
    }
    return info.singer
  }
}

#Preview {
  let container = PreviewContainer.make()
  return MusicToggleSourceSheet(
    song: previewSong("p1", "晴天", "周杰伦"),
    listID: UserLibraryStore.defaultID,
    playback: container.playback
  )
  .previewEnvironment(container)
}
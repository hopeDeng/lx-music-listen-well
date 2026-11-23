import SwiftUI

/// 列表内搜索浮层，复刻 Android `Mylist/MusicList/ListMusicSearch.tsx`：
/// 输入框 + 200ms 防抖，对当前列表歌曲 name/singer/albumName 做小写包含匹配；
/// 行高 46：歌名 + 歌手(专辑) + 来源；点击行回调定位/播放，点击空白关闭。
struct ListMusicSearchOverlay: View {
  let songs: [MusicInfo]
  var onSelect: (MusicInfo) -> Void
  var onDismiss: () -> Void

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  @State private var keyword = ""
  @State private var results: [MusicInfo] = []
  @State private var debounceTask: DispatchWorkItem?
  @FocusState private var isFocused: Bool

  var body: some View {
    GeometryReader { geometry in
      VStack(spacing: 0) {
        searchBar
        ScrollView(showsIndicators: false) {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(results.enumerated()), id: \.offset) { _, song in
              resultRow(song)
            }
          }
        }
        .frame(maxHeight: geometry.size.height * 0.8)
        .background(themeManager.color("c-content-background"))

        Spacer(minLength: 0)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
      .onTapGesture { onDismiss() }
    }
    .onAppear { isFocused = true }
    .onDisappear { debounceTask?.cancel() }
    .onChange(of: songs) { _ in scheduleSearch() }
  }

  // MARK: - 搜索栏（对照 MusicList/ListSearchBar：高 38 + 底部分隔线）

  private var searchBar: some View {
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font-label"))

      TextField(i18n.t("nav_search"), text: $keyword)
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .submitLabel(.search)
        .focused($isFocused)
        .onChange(of: keyword) { _ in scheduleSearch() }

      if !keyword.isEmpty {
        Button {
          keyword = ""
          results = []
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font-label"))
        }
        .buttonStyle(.plain)
      }

      Button(i18n.t("cancel")) {
        onDismiss()
      }
      .font(.system(size: 14))
      .foregroundColor(themeManager.color("c-font"))
      .buttonStyle(.plain)
    }
    .padding(.horizontal, 15)
    .frame(height: 38)
    .background(themeManager.color("c-content-background"))
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  // MARK: - 结果行（对照 ListMusicSearch ITEM_HEIGHT 46）

  private func resultRow(_ song: MusicInfo) -> some View {
    Button {
      onSelect(song)
    } label: {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(song.name)
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font"))
            .lineLimit(1)
          Text(subtitle(song))
            .font(.system(size: 12))
            .foregroundColor(themeManager.color("c-font-label"))
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        Text(song.source)
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
      }
      .padding(.horizontal, 15)
      .frame(height: 46)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func subtitle(_ song: MusicInfo) -> String {
    if let album = song.albumName, !album.isEmpty {
      return "\(song.singer) (\(album))"
    }
    return song.singer
  }

  // MARK: - 200ms 防抖（对照 debounceSearchList）

  private func scheduleSearch() {
    debounceTask?.cancel()
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else {
      results = []
      return
    }
    let task = DispatchWorkItem {
      results = Self.filter(songs, keyword: text)
    }
    debounceTask = task
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: task)
  }

  /// 小写包含匹配 name/singer/albumName（对照 searchListMusic 的全匹配分支）
  static func filter(_ songs: [MusicInfo], keyword: String) -> [MusicInfo] {
    let lower = keyword.lowercased()
    return songs.filter { song in
      song.name.lowercased().contains(lower)
        || song.singer.lowercased().contains(lower)
        || (song.albumName?.lowercased().contains(lower) ?? false)
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return ListMusicSearchOverlay(
    songs: container.library.defaultList.songs,
    onSelect: { _ in },
    onDismiss: {}
  )
  .previewEnvironment(container)
}
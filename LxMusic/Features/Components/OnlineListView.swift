import SwiftUI

enum OnlineListLoadStatus: Equatable {
  case idle, loading, end, error
}

struct OnlineListView: View {
  let songs: [OnlineSong]
  var status: OnlineListLoadStatus = .idle
  var showSource: Bool? = nil
  @ObservedObject var playback: PlaybackController
  var listID: String? = nil
  var jumpToIndex: Int? = nil
  var onLoadMore: () -> Void = {}
  var onRefresh: (() -> Void)? = nil
  var header: AnyView? = nil
  var showsBuiltInHeader: Bool = true

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var dislike: DislikeStore

  private var effectiveShowSource: Bool {
    showSource ?? settings.bool("list.isShowSource")
  }

  var body: some View {
    ZStack(alignment: .bottom) {
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing: 0) {
            if showsBuiltInHeader, let header {
              header
            }
            ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
              songRow(index: index, song: song)
                .onAppear {
                  if index == songs.count - 1 { triggerLoadMore() }
                }
            }
            footer
          }
        }
        .modifier(OptionalRefresh(onRefresh: onRefresh))
        .onChange(of: jumpToIndex) { target in
          guard let target, songs.indices.contains(target) else { return }
          withAnimation { proxy.scrollTo(target, anchor: .center) }
        }
      }
    }
  }

  @ViewBuilder
  private var footer: some View {
    switch status {
    case .idle:
      EmptyView()
    case .loading:
      HStack(spacing: 6) {
        ProgressView()
        Text(i18n.t("list_loading"))
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
      }
      .frame(maxWidth: .infinity)
      .padding(10)
    case .end:
      Text(i18n.t("list_end"))
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font-label"))
        .frame(maxWidth: .infinity)
        .padding(10)
    case .error:
      Button {
        onLoadMore()
      } label: {
        Text(i18n.t("list_error"))
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(maxWidth: .infinity)
          .padding(10)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
  }

  private func songRow(index: Int, song: OnlineSong) -> LibrarySongRow {
    let info = MusicInfo(onlineSong: song)
    return LibrarySongRow(
      song: info,
      index: index,
      isCurrent: isCurrent(info),
      isLoading: playback.loadingSongID == info.id,
      isLoved: library.isLoved(info),
      showSource: effectiveShowSource,
      onPlay: { play(index) },
      onPlayNext: { playback.playNext(info) },
      onToggleLove: { library.toggleLove(info) },
      onRemove: removeAction(for: info),
      removeTitle: "从歌单移除",
      isDisliked: dislike.hasDislike(info),
      onDislike: {
        dislike.add(name: info.name, singer: info.singer)
        if playback.current?.id == info.id && playback.current?.source == info.source {
          playback.playNext(manual: true)
        }
      }
    )
  }

  private func triggerLoadMore() {
    guard status == .idle, !songs.isEmpty else { return }
    onLoadMore()
  }

  private func play(_ index: Int) {
    guard songs.indices.contains(index) else { return }
    let info = MusicInfo(onlineSong: songs[index])
    if settings.bool("list.isClickPlayList") {
      playback.play(
        queue: songs.map(MusicInfo.init(onlineSong:)),
        startingAt: index,
        listID: listID
      )
    } else {
      playback.playSingle(info)
    }
  }

  private func isCurrent(_ info: MusicInfo) -> Bool {
    guard let current = playback.current else { return false }
    return current.id == info.id && current.source == info.source
  }

  private func removeAction(for info: MusicInfo) -> (() -> Void)? {
    guard let listID = listID,
          listID != UserLibraryStore.loveID,
          listID != UserLibraryStore.tempID else { return nil }
    return { library.remove(info, from: listID) }
  }
}

private struct OptionalRefresh: ViewModifier {
  let onRefresh: (() -> Void)?

  func body(content: Content) -> some View {
    if let onRefresh {
      content.refreshable { onRefresh() }
    } else {
      content
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return OnlineListView(
    songs: [
      previewSong("s1", "晴天", "周杰伦"),
      previewSong("s2", "稻香", "周杰伦"),
    ],
    playback: container.playback
  )
  .previewEnvironment(container)
}

#Preview {
  let container = PreviewContainer.make()
  return Text("预览").modifier(OptionalRefresh(onRefresh: {}))
    .previewEnvironment(container)
}

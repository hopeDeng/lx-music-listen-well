import SwiftUI

struct RecentSongsView: View {
  @ObservedObject var playback: PlaybackController
  @EnvironmentObject private var library: UserLibraryStore
  @State private var confirmClear = false

  private var songs: [MusicInfo] { library.recent }

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(spacing: 0) {
        DetailHeaderView(
          title: "最近播放",
          subtitle: "最近播放的歌曲，按时间倒序",
          songCount: songs.count,
          coverIcon: "clock.arrow.circlepath",
          coverColors: [LxTheme.blue, LxTheme.cyan],
          onPlayAll: playAll
        )

        if songs.isEmpty {
          EmptyStateView(
            systemImage: "clock.arrow.circlepath",
            title: "还没有播放记录",
            message: "播放过的歌曲会出现在这里"
          )
          .padding(.top, 20)
        } else {
          LazyVStack(spacing: 0) {
            ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
              LibrarySongRow(
                song: song,
                index: index + 1,
                isCurrent: playback.current?.id == song.id,
                isLoading: playback.loadingSongID == song.id,
                isLoved: library.isLoved(song),
                onPlay: { playback.playSingle(song) },
                onPlayNext: { playback.playNext(song) },
                onToggleLove: { library.toggleLove(song) },
                onRemove: nil
              )
              .padding(.horizontal, LxTheme.pagePadding)

              if index < songs.count - 1 {
                Divider().background(LxTheme.line).padding(.leading, LxTheme.pagePadding + 58)
              }
            }
          }
          .padding(.bottom, 24)
        }
      }
    }
    .background(LxTheme.glow.ignoresSafeArea())
    .navigationTitle("最近播放")
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarHidden(false)
    .toolbar {
      ToolbarItem(placement: .navigationBarTrailing) {
        if !songs.isEmpty {
          Button("清空") { confirmClear = true }
            .foregroundColor(LxTheme.dim)
        }
      }
    }
    .alert("清空最近播放", isPresented: $confirmClear) {
      Button("取消", role: .cancel) {}
      Button("清空", role: .destructive) { library.clearRecent() }
    } message: {
      Text("确定要清空最近播放记录吗？")
    }
  }

  private func playAll() {
    guard !songs.isEmpty else { return }
    playback.play(queue: songs, startingAt: 0)
  }
}

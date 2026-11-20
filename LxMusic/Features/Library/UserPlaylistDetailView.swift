import SwiftUI

struct UserPlaylistDetailView: View {
  let playlistID: String
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var library: UserLibraryStore
  @Environment(\.presentationMode) private var presentationMode

  @State private var showRename = false
  @State private var confirmDelete = false

  private var playlist: UserPlaylist? { library.playlist(id: playlistID) }
  private var songs: [MusicInfo] { playlist?.songs ?? [] }

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(spacing: 0) {
        DetailHeaderView(
          title: playlist?.name ?? "",
          subtitle: playlistSubtitle,
          songCount: songs.count,
          coverIcon: playlist?.isLoved == true ? "heart.fill" : "music.note.list",
          coverColors: playlist?.isLoved == true
            ? [LxTheme.pink, LxTheme.violet]
            : [LxTheme.violet, LxTheme.blue],
          onPlayAll: playAll
        )

        if songs.isEmpty {
          EmptyStateView(
            systemImage: "music.note.list",
            title: "歌单还是空的",
            message: "在歌曲上长按或点击更多即可添加到这里"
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
                onRemove: playlist?.isLoved == true ? nil : { library.remove(song, from: playlistID) }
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
    .navigationTitle(playlist?.name ?? "歌单")
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarHidden(false)
    .toolbar {
      ToolbarItem(placement: .navigationBarTrailing) {
        if playlist?.isLoved != true {
          Menu {
            Button {
              showRename = true
            } label: {
              Label("重命名", systemImage: "pencil")
            }
            Button(role: .destructive) {
              confirmDelete = true
            } label: {
              Label("删除歌单", systemImage: "trash")
            }
          } label: {
            Image(systemName: "ellipsis.circle")
              .foregroundColor(.white)
          }
        }
      }
    }
    .sheet(isPresented: $showRename) {
      PlaylistNameSheet(
        title: "重命名歌单",
        initialName: playlist?.name ?? "",
        commitTitle: "保存"
      ) { name in
        library.rename(playlistID, to: name)
      }
    }
    .alert("删除歌单", isPresented: $confirmDelete) {
      Button("取消", role: .cancel) {}
      Button("删除", role: .destructive) {
        library.delete(playlistID)
        presentationMode.wrappedValue.dismiss()
      }
    } message: {
      Text("确定要删除「\(playlist?.name ?? "")」吗？")
    }
  }

  private var playlistSubtitle: String {
    if playlist?.isLoved == true {
      return "喜欢的歌曲都在这里"
    }
    return "自建歌单 · 按添加顺序排列"
  }

  private func playAll() {
    guard !songs.isEmpty else { return }
    playback.play(queue: songs, startingAt: 0)
  }
}

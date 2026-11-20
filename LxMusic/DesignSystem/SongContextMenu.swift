import SwiftUI

struct SongContextMenu: ViewModifier {
  let song: OnlineSong
  @ObservedObject var playback: PlaybackController
  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var downloads: DownloadService
  @State private var showShare = false
  @State private var showDetail = false

  func body(content: Content) -> some View {
    content
      .contextMenu {
        let info = MusicInfo(onlineSong: song)
        let loved = library.isLoved(info)
        let downloaded = downloads.isDownloaded(info)
        let downloading = downloads.downloadingIDs.contains(info.id)

        Button {
          showDetail = true
        } label: {
          Label("歌曲详情", systemImage: "info.circle")
        }

        Button {
          library.toggleLove(info)
        } label: {
          Label(loved ? "取消收藏" : "收藏", systemImage: loved ? "heart.slash" : "heart")
        }

        if !library.userPlaylists.isEmpty {
          Menu {
            ForEach(library.userPlaylists) { playlist in
              Button {
                library.add(info, to: playlist.id)
              } label: {
                Label(
                  playlist.name,
                  systemImage: library.contains(info, in: playlist.id) ? "checkmark" : "music.note.list"
                )
              }
            }
          } label: {
            Label("添加到歌单", systemImage: "text.badge.plus")
          }
        }

        Button {
          playback.playNext(info)
        } label: {
          Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
        }

        Button {
          downloads.download(info)
        } label: {
          Label(
            downloading ? "下载中…" : (downloaded ? "重新下载" : "下载到本地"),
            systemImage: "arrow.down.circle"
          )
        }
        .disabled(downloading)

        Button {
          showShare = true
        } label: {
          Label("分享", systemImage: "square.and.arrow.up")
        }
      }
      .sheet(isPresented: $showShare) {
        ShareSheet(items: ["\(song.name) - \(song.singer)"])
      }
      .sheet(isPresented: $showDetail) {
        SongDetailView(song: song, playback: playback)
      }
  }
}

extension View {
  func songContextMenu(song: OnlineSong, playback: PlaybackController) -> some View {
    modifier(SongContextMenu(song: song, playback: playback))
  }
}

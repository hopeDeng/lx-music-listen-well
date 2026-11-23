import SwiftUI

struct PlayerQueueSheet: View {
  @ObservedObject var playback: PlaybackController
  @EnvironmentObject private var library: UserLibraryStore
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ZStack {
      LxTheme.glow.ignoresSafeArea()

      VStack(spacing: 0) {
        HStack {
          Color.clear.frame(width: 32, height: 32)

          Text("播放队列")
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(LxTheme.text)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)

          Button {
            dismiss()
          } label: {
            Image(systemName: "xmark")
              .font(.system(size: 14, weight: .semibold))
              .foregroundColor(LxTheme.dim)
              .frame(width: 32, height: 32)
              .background(LxTheme.fill)
              .clipShape(Circle())
          }
          .buttonStyle(.plain)
          .frame(width: 32)
        }
        .padding(.horizontal, LxTheme.pagePadding)
        .padding(.top, 18)
        .padding(.bottom, 8)

        if playback.queue.isEmpty {
          Spacer()
          EmptyStateView(systemImage: "music.note.list", title: "队列是空的")
          Spacer()
        } else {
          ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 0) {
              ForEach(Array(playback.queue.enumerated()), id: \.offset) { index, song in
                Button {
                  playback.play(queue: playback.queue, startingAt: index)
                  dismiss()
                } label: {
                  row(song, index: index)
                }
                .buttonStyle(.plain)
                .contextMenu {
                  Button {
                    library.toggleLove(song)
                  } label: {
                    Label(
                      library.isLoved(song) ? "取消收藏" : "收藏",
                      systemImage: library.isLoved(song) ? "heart.slash" : "heart"
                    )
                  }

                  if !library.userPlaylists.isEmpty {
                    Menu {
                      ForEach(library.userPlaylists) { playlist in
                        Button {
                          library.add(song, to: playlist.id)
                        } label: {
                          Label(
                            playlist.name,
                            systemImage: library.contains(song, in: playlist.id)
                              ? "checkmark"
                              : "music.note.list"
                          )
                        }
                      }
                    } label: {
                      Label("加入歌单", systemImage: "text.badge.plus")
                    }
                  }

                  Button(role: .destructive) {
                    playback.removeFromQueue(at: index)
                  } label: {
                    Label("从队列移除", systemImage: "minus.circle")
                  }
                }

                if index < playback.queue.count - 1 {
                  Divider().background(LxTheme.line).padding(.leading, 42)
                }
              }
            }
            .padding(.horizontal, LxTheme.pagePadding)
            .padding(.bottom, 20)
          }
        }
      }
    }
  }

  private func row(_ song: MusicInfo, index: Int) -> some View {
    let current = playback.currentIndex == index
    return HStack(spacing: 12) {
      Text("\(index + 1)")
        .font(.system(size: 12.5, weight: .semibold))
        .foregroundColor(current ? LxTheme.cyan : LxTheme.faint)
        .frame(width: 22, alignment: .trailing)
      VStack(alignment: .leading, spacing: 3) {
        Text(song.name)
          .font(.system(size: 14, weight: current ? .semibold : .regular))
          .foregroundColor(current ? LxTheme.cyan : LxTheme.text)
          .lineLimit(1)
        Text(song.singer)
          .font(.system(size: 11))
          .foregroundColor(LxTheme.faint)
          .lineLimit(1)
      }
      Spacer(minLength: 0)
      if current {
        Image(systemName: "waveform")
          .font(.system(size: 14))
          .foregroundColor(LxTheme.cyan)
      }
    }
    .padding(.vertical, 9)
    .contentShape(Rectangle())
  }
}

#Preview {
  let container = PreviewContainer.make()
  return PlayerQueueSheet(playback: container.playback)
    .previewEnvironment(container)
}

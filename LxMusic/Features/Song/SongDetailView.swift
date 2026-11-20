import SwiftUI

private struct LyricServiceKey: EnvironmentKey {
  static let defaultValue: LyricService? = nil
}

extension EnvironmentValues {
  var lyricService: LyricService? {
    get { self[LyricServiceKey.self] }
    set { self[LyricServiceKey.self] = newValue }
  }
}

struct SongDetailView: View {
  let song: OnlineSong
  @ObservedObject var playback: PlaybackController
  @Environment(\.dismiss) private var dismiss
  @Environment(\.lyricService) private var lyricService
  @Environment(\.onlineSourceService) private var onlineSourceService
  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var downloads: DownloadService

  @State private var lyric: Lyric?
  @State private var loadingLyric = false
  @State private var showShare = false
  @State private var showComments = false
  @State private var toastText: String?

  private var info: MusicInfo { MusicInfo(onlineSong: song) }

  var body: some View {
    ZStack {
      LxTheme.glow.ignoresSafeArea()

      ScrollView(showsIndicators: false) {
        VStack(spacing: 0) {
          topBar
          artwork
          titleBlock
          metaRow
          playButton
          actionRow
          lyricCard
        }
        .padding(.bottom, 28)
      }
    }
    .overlay(alignment: .top) { toastView }
    .sheet(isPresented: $showShare) {
      ShareSheet(items: ["\(song.name) - \(song.singer)"])
    }
    .sheet(isPresented: $showComments) {
      if let service = onlineSourceService {
        CommentView(song: info, service: service, playbackSong: { playback.current })
      }
    }
    .task { await loadLyric() }
  }

  private var topBar: some View {
    HStack {
      Button {
        dismiss()
      } label: {
        Image(systemName: "xmark")
          .font(.system(size: 14, weight: .semibold))
          .foregroundColor(LxTheme.text)
          .frame(width: 36, height: 36)
          .background(LxTheme.fill)
          .clipShape(Circle())
      }
      .buttonStyle(.plain)

      Spacer()

      Text("歌曲详情")
        .font(.system(size: 15, weight: .semibold))
        .foregroundColor(LxTheme.text)

      Spacer()

      Button {
        showShare = true
      } label: {
        Image(systemName: "square.and.arrow.up")
          .font(.system(size: 15, weight: .semibold))
          .foregroundColor(LxTheme.text)
          .frame(width: 36, height: 36)
          .background(LxTheme.fill)
          .clipShape(Circle())
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 14)
  }

  private var artwork: some View {
    CoverImage(url: song.picUrl, size: 208, radius: 22, seed: song.id)
      .shadow(color: LxTheme.shadow, radius: 26, x: 0, y: 16)
      .padding(.top, 24)
  }

  private var titleBlock: some View {
    VStack(spacing: 7) {
      Text(song.name)
        .font(.system(size: 22, weight: .bold))
        .foregroundColor(LxTheme.text)
        .multilineTextAlignment(.center)
        .lineLimit(2)
      Text(song.singer)
        .font(.system(size: 14))
        .foregroundColor(LxTheme.dim)
        .lineLimit(1)
    }
    .padding(.horizontal, 28)
    .padding(.top, 20)
  }

  private var metaRow: some View {
    HStack(spacing: 8) {
      SourceBadge(source: song.source)
      if let album = song.albumName, !album.isEmpty {
        metaChip(album)
      }
      if let interval = song.interval, !interval.isEmpty {
        metaChip(interval)
      }
    }
    .padding(.horizontal, 28)
    .padding(.top, 12)
  }

  private var playButton: some View {
    Button {
      playback.play(info)
    } label: {
      HStack(spacing: 8) {
        Image(systemName: "play.fill")
          .font(.system(size: 15, weight: .bold))
        Text("播放")
          .font(.system(size: 15, weight: .semibold))
      }
      .foregroundColor(.white)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 13)
      .background(LxTheme.gradient)
      .clipShape(Capsule())
      .shadow(color: LxTheme.violet.opacity(0.32), radius: 14, x: 0, y: 6)
    }
    .buttonStyle(.plain)
    .padding(.horizontal, 24)
    .padding(.top, 24)
  }

  private var actionRow: some View {
    HStack(spacing: 8) {
      Button {
        library.toggleLove(info)
      } label: {
        actionLabel(
          icon: library.isLoved(info) ? "heart.fill" : "heart",
          title: library.isLoved(info) ? "已收藏" : "收藏",
          tint: library.isLoved(info) ? LxTheme.pink : LxTheme.text
        )
      }
      .buttonStyle(.plain)

      Button {
        playback.playNext(info)
        showToast("已加入下一首")
      } label: {
        actionLabel(
          icon: "text.line.first.and.arrowtriangle.forward",
          title: "下一首",
          tint: LxTheme.text
        )
      }
      .buttonStyle(.plain)

      Button {
        downloads.download(info)
      } label: {
        actionLabel(
          icon: downloads.downloadingIDs.contains(info.id) ? "arrow.down.circle.fill" : "arrow.down.circle",
          title: downloads.downloadingIDs.contains(info.id) ? "下载中" : "下载",
          tint: downloads.downloadingIDs.contains(info.id) ? LxTheme.cyan : LxTheme.text
        )
      }
      .buttonStyle(.plain)
      .disabled(downloads.downloadingIDs.contains(info.id))

      Menu {
        if library.userPlaylists.isEmpty {
          Text("暂无自建歌单")
        } else {
          ForEach(library.userPlaylists) { playlist in
            Button {
              library.add(info, to: playlist.id)
              showToast("已添加到「\(playlist.name)」")
            } label: {
              Label(
                playlist.name,
                systemImage: library.contains(info, in: playlist.id) ? "checkmark" : "music.note.list"
              )
            }
          }
        }
      } label: {
        actionLabel(icon: "text.badge.plus", title: "歌单", tint: LxTheme.text)
      }

      Button {
        if onlineSourceService == nil {
          showToast("在线源暂不可用")
        } else {
          showComments = true
        }
      } label: {
        actionLabel(icon: "text.bubble", title: "评论", tint: LxTheme.text)
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, 24)
    .padding(.top, 18)
  }

  private var lyricCard: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("歌词")
          .font(.system(size: 15, weight: .semibold))
          .foregroundColor(LxTheme.text)
        Spacer()
        if let lyric, !lyric.lines.isEmpty {
          Text("\(lyric.lines.count) 行")
            .font(.system(size: 11))
            .foregroundColor(LxTheme.faint)
        }
      }

      lyricContent
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .lxCard(padding: 16)
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 24)
  }

  @ViewBuilder
  private var lyricContent: some View {
    if loadingLyric {
      HStack(spacing: 8) {
        ProgressView().tint(LxTheme.dim)
        Text("正在加载歌词…")
          .font(.system(size: 12))
          .foregroundColor(LxTheme.dim)
      }
      .padding(.vertical, 6)
    } else if let lyric, !lyric.lines.isEmpty {
      VStack(alignment: .leading, spacing: 7) {
        ForEach(Array(lyric.lines.prefix(8).enumerated()), id: \.offset) { _, line in
          HStack(alignment: .top, spacing: 8) {
            Text(formatTime(line.time))
              .font(.system(size: 10.5).monospacedDigit())
              .foregroundColor(LxTheme.faint)
              .frame(width: 40, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
              Text(line.text)
                .font(.system(size: 12.5))
                .foregroundColor(LxTheme.dim)
              if let translation = line.translation, !translation.isEmpty {
                Text(translation)
                  .font(.system(size: 11))
                  .foregroundColor(LxTheme.faint)
              }
            }
          }
        }
        if lyric.lines.count > 8 {
          Text("…")
            .font(.system(size: 12))
            .foregroundColor(LxTheme.faint)
            .padding(.leading, 48)
        }
      }
    } else if let plain = lyric?.plainText, !plain.isEmpty {
      Text(plain)
        .font(.system(size: 12.5))
        .foregroundColor(LxTheme.dim)
        .lineLimit(8)
    } else {
      Text("暂无歌词")
        .font(.system(size: 12.5))
        .foregroundColor(LxTheme.faint)
        .padding(.vertical, 4)
    }
  }

  @ViewBuilder
  private var toastView: some View {
    if let toastText {
      Text(toastText)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundColor(LxTheme.text)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(LxTheme.surface2.opacity(0.96))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(LxTheme.line, lineWidth: 1))
        .padding(.top, 58)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
  }

  private func actionLabel(icon: String, title: String, tint: Color) -> some View {
    VStack(spacing: 6) {
      Image(systemName: icon)
        .font(.system(size: 19))
      Text(title)
        .font(.system(size: 10))
    }
    .foregroundColor(tint)
    .frame(maxWidth: .infinity)
    .contentShape(Rectangle())
  }

  private func metaChip(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 11))
      .foregroundColor(LxTheme.dim)
      .lineLimit(1)
      .padding(.horizontal, 9)
      .padding(.vertical, 4)
      .background(LxTheme.fill)
      .clipShape(Capsule())
      .overlay(Capsule().stroke(LxTheme.line, lineWidth: 0.8))
  }

  private func loadLyric() async {
    if let current = playback.current, current.id == info.id, let playing = playback.lyric {
      lyric = playing
      return
    }
    guard let lyricService else { return }
    loadingLyric = true
    let loaded = await lyricService.lyric(for: info)
    loadingLyric = false
    lyric = loaded
  }

  private func showToast(_ message: String) {
    withAnimation(.easeInOut(duration: 0.2)) { toastText = message }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
      withAnimation(.easeInOut(duration: 0.2)) { toastText = nil }
    }
  }

  private func formatTime(_ time: TimeInterval) -> String {
    guard time.isFinite, time > 0 else { return "00:00" }
    let total = Int(time.rounded())
    return String(format: "%02d:%02d", total / 60, total % 60)
  }
}

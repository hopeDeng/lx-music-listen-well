import SwiftUI
import UniformTypeIdentifiers

struct MineView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var favorites: FavoriteSongListStore
  @EnvironmentObject private var localMusic: LocalMusicStore
  @EnvironmentObject private var account: AccountStore

  @State private var showCreatePlaylist = false
  @State private var showAccountBinding = false
  @State private var showImporter = false
  @State private var pendingDelete: MusicInfo?

  init(container: AppContainer, playback: PlaybackController) {
    self.container = container
    self.playback = playback
  }

  private var songs: [MusicInfo] { localMusic.songs }

  private static var audioTypes: [UTType] {
    var types: [UTType] = [.audio]
    for ext in ["flac", "ape", "opus"] {
      if let type = UTType(filenameExtension: ext) { types.append(type) }
    }
    return types
  }

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(alignment: .leading, spacing: 0) {
        accountHeader

        quickLinks

        favoriteSection

        SectionTitleView(title: "我的歌单", actionTitle: "新建", action: {
          showCreatePlaylist = true
        })

        playlistSection

        SectionTitleView(title: "本地音乐", actionTitle: "导入", action: {
          showImporter = true
        })

        localSection

        SectionTitleView(title: "设置")

        mineEntries
      }
      .padding(.bottom, 24)
    }
    .background(LxTheme.glow.ignoresSafeArea())
    .sheet(isPresented: $showCreatePlaylist) {
      PlaylistNameSheet(title: "新建歌单", commitTitle: "创建") { name in
        library.createPlaylist(name: name)
      }
    }
    .sheet(isPresented: $showAccountBinding) {
      AccountBindingView()
    }
    .fileImporter(
      isPresented: $showImporter,
      allowedContentTypes: Self.audioTypes,
      allowsMultipleSelection: true
    ) { result in
      guard case let .success(urls) = result else { return }
      localMusic.importFiles(urls)
    }
    .alert("删除本地文件", isPresented: Binding(
      get: { pendingDelete != nil },
      set: { if !$0 { pendingDelete = nil } }
    )) {
      Button("取消", role: .cancel) { pendingDelete = nil }
      Button("删除", role: .destructive) {
        if let song = pendingDelete { localMusic.delete(song) }
        pendingDelete = nil
      }
    } message: {
      Text("将从本地音乐中移除「\(pendingDelete?.name ?? "")」，并删除已导入的文件。")
    }
  }

  private var accountHeader: some View {
    HStack(spacing: 8) {
      NavBackButton(bordered: false)
      Spacer(minLength: 8)

      Button {
        showAccountBinding = true
      } label: {
        HStack(spacing: 10) {
          VStack(alignment: .trailing, spacing: 3) {
            Text(account.displayName)
              .font(.system(size: 14.5, weight: .semibold))
              .foregroundColor(LxTheme.text)
              .lineLimit(1)
            Text(account.platformLabel)
              .font(.system(size: 11))
              .foregroundColor(LxTheme.faint)
              .lineLimit(1)
          }

          ZStack {
            Circle()
              .fill(
                LinearGradient(
                  colors: [Color(hex: 0xF472B6), LxTheme.violet],
                  startPoint: .topLeading,
                  endPoint: .bottomTrailing
                )
              )
            if account.isBound {
              Text(account.avatarText)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)
            } else {
              Image(systemName: "person.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
            }
          }
          .frame(width: 40, height: 40)
          .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 1.5))
        }
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 10)
    .padding(.bottom, 4)
  }

  private var quickLinks: some View {
    HStack(spacing: 12) {
      NavigationLink {
        UserPlaylistDetailView(playlistID: UserLibraryStore.loveID, playback: playback)
      } label: {
        quickCard(
          icon: "heart.fill",
          title: "我的收藏",
          count: library.lovedSongs.count,
          colors: [LxTheme.pink, LxTheme.violet]
        )
      }
      .buttonStyle(.plain)

      NavigationLink {
        RecentSongsView(playback: playback)
      } label: {
        quickCard(
          icon: "clock.arrow.circlepath",
          title: "最近播放",
          count: library.recent.count,
          colors: [LxTheme.blue, LxTheme.cyan]
        )
      }
      .buttonStyle(.plain)
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 16)
  }

  @ViewBuilder
  private var favoriteSection: some View {
    if !favorites.items.isEmpty {
      SectionTitleView(title: "收藏歌单")

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(alignment: .top, spacing: 12) {
          ForEach(favorites.items) { item in
            NavigationLink {
              favoriteDestination(item)
            } label: {
              favoriteCard(item)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, LxTheme.pagePadding)
      }
    }
  }

  @ViewBuilder
  private func favoriteDestination(_ item: FavoriteSongList) -> some View {
    switch item.kind {
    case .songList:
      SongListDetailView(
        service: container.onlineService,
        source: item.source,
        id: item.listID,
        title: item.name,
        cover: item.cover,
        playback: playback
      )
    case .board:
      BoardDetailView(
        service: container.onlineService,
        source: item.source,
        bangid: item.listID,
        title: item.name,
        playback: playback
      )
    }
  }

  private func favoriteCard(_ item: FavoriteSongList) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      CoverImage(url: item.cover, size: 112, radius: 14, seed: item.name)
      Text(item.name)
        .font(.system(size: 12.5, weight: .medium))
        .foregroundColor(LxTheme.text)
        .lineLimit(1)
      Text(item.kind == .board ? "排行榜" : "歌单")
        .font(.system(size: 10.5))
        .foregroundColor(LxTheme.faint)
    }
    .frame(width: 112, alignment: .leading)
  }

  private func quickCard(icon: String, title: String, count: Int, colors: [Color]) -> some View {
    HStack(spacing: 11) {
      Image(systemName: icon)
        .font(.system(size: 16, weight: .semibold))
        .foregroundColor(.white)
        .frame(width: 38, height: 38)
        .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.system(size: 14, weight: .medium))
          .foregroundColor(LxTheme.text)
        Text("\(count) 首")
          .font(.system(size: 11))
          .foregroundColor(LxTheme.faint)
      }
      Spacer(minLength: 0)
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(LxTheme.surface)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .stroke(LxTheme.line, lineWidth: 1)
    )
  }

  private var playlistSection: some View {
    VStack(spacing: 0) {
      if library.userPlaylists.isEmpty {
        Button {
          showCreatePlaylist = true
        } label: {
          HStack(spacing: 12) {
            Image(systemName: "plus")
              .font(.system(size: 15, weight: .semibold))
              .foregroundColor(LxTheme.cyan)
              .frame(width: 26)
            Text("创建你的第一个歌单")
              .font(.system(size: 14))
              .foregroundColor(LxTheme.dim)
            Spacer()
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 16)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      } else {
        ForEach(Array(library.userPlaylists.enumerated()), id: \.element.id) { index, playlist in
          NavigationLink {
            UserPlaylistDetailView(playlistID: playlist.id, playback: playback)
          } label: {
            playlistRow(playlist)
          }
          .buttonStyle(.plain)

          if index < library.userPlaylists.count - 1 {
            divider
          }
        }
      }
    }
    .lxCard(padding: 0)
    .padding(.horizontal, LxTheme.pagePadding)
  }

  private func playlistRow(_ playlist: UserPlaylist) -> some View {
    HStack(spacing: 12) {
      Image(systemName: "music.note.list")
        .font(.system(size: 15, weight: .semibold))
        .foregroundColor(.white)
        .frame(width: 38, height: 38)
        .background(
          LinearGradient(
            colors: [LxTheme.violet.opacity(0.9), LxTheme.blue.opacity(0.9)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

      VStack(alignment: .leading, spacing: 3) {
        Text(playlist.name)
          .font(.system(size: 14.5))
          .foregroundColor(LxTheme.text)
          .lineLimit(1)
        Text("\(playlist.songs.count) 首歌曲")
          .font(.system(size: 11))
          .foregroundColor(LxTheme.faint)
      }
      Spacer(minLength: 0)
      Image(systemName: "chevron.right")
        .font(.system(size: 11, weight: .semibold))
        .foregroundColor(LxTheme.faint)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 11)
    .contentShape(Rectangle())
  }

  @ViewBuilder
  private var localSection: some View {
    if songs.isEmpty {
      EmptyStateView(
        systemImage: "music.note.house",
        title: "还没有本地歌曲",
        message: "可在设置中导入音源脚本后在线播放"
      )
    } else {
      LazyVStack(spacing: 0) {
        ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
          LibrarySongRow(
            song: song,
            isCurrent: playback.current?.id == song.id,
            isLoading: playback.loadingSongID == song.id,
            isLoved: library.isLoved(song),
            onPlay: { playback.playSingle(song) },
            onPlayNext: { playback.playNext(song) },
            onToggleLove: { library.toggleLove(song) },
            onRemove: { pendingDelete = song },
            removeTitle: "删除本地文件"
          )
          .padding(.horizontal, LxTheme.pagePadding)

          if index < songs.count - 1 {
            Divider().background(LxTheme.line).padding(.leading, LxTheme.pagePadding + 58)
          }
        }
      }
    }
  }

  private var mineEntries: some View {
    VStack(spacing: 0) {
      NavigationLink {
        SettingsView(container: container, sourceManager: container.sourceManager)
      } label: {
        entryRow(icon: "gearshape", title: "设置", detail: "音源、播放与同步")
      }
      .buttonStyle(.plain)
      divider
      NavigationLink {
        AboutView()
      } label: {
        entryRow(icon: "info.circle", title: "关于", detail: "版本与说明")
      }
      .buttonStyle(.plain)
    }
    .lxCard(padding: 0)
    .padding(.horizontal, LxTheme.pagePadding)
  }

  private var divider: some View {
    Rectangle()
      .fill(LxTheme.line)
      .frame(height: 1)
      .padding(.leading, 50)
  }

  private func entryRow(icon: String, title: String, detail: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .font(.system(size: 16, weight: .medium))
        .foregroundColor(LxTheme.cyan)
        .frame(width: 26)
      Text(title)
        .font(.system(size: 14.5))
        .foregroundColor(LxTheme.text)
      Spacer()
      Text(detail)
        .font(.system(size: 11.5))
        .foregroundColor(LxTheme.faint)

      Image(systemName: "chevron.right")
        .font(.system(size: 11, weight: .semibold))
        .foregroundColor(LxTheme.faint)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 14)
    .contentShape(Rectangle())
  }
}

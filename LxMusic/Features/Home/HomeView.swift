import SwiftUI

private enum HomeTab: String, CaseIterable, Identifiable {
  case featured
  case favorites
  case playlists

  var id: String { rawValue }

  var title: String {
    switch self {
    case .featured: return "为你精选"
    case .favorites: return "我的收藏"
    case .playlists: return "我的歌单"
    }
  }

  var shortTitle: String {
    switch self {
    case .featured: return "精选"
    case .favorites: return "收藏"
    case .playlists: return "歌单"
    }
  }
}

struct HomeView: View {
  @ObservedObject var viewModel: HomeViewModel
  @ObservedObject var playback: PlaybackController
  let songListService: OnlineSongListProviding
  let boardService: OnlineBoardProviding
  let onSearch: (String) -> Void
  let onLeaderboard: () -> Void
  let onSongListPlaza: () -> Void
  let onProfile: () -> Void

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var account: AccountStore
  @AppStorage("home.content.source") private var contentSource = "auto"
  @State private var selectedBoardID: String?
  @State private var searchText = ""
  @State private var homeTab: HomeTab = .featured
  @State private var showCreatePlaylist = false

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(alignment: .leading, spacing: 0) {
        header

        quickEntries

        sectionHeader

        tabContent
          .animation(.easeInOut(duration: 0.2), value: homeTab)

        SectionTitleView(title: "动听排行榜", actionTitle: "全部", action: onLeaderboard)

        ForEach(viewModel.previewBoards) { board in
          ChartPreviewCard(
            board: board,
            songs: viewModel.songs(for: board),
            isCurrent: { playback.current?.id == $0.id },
            onPlay: { index in play(board: board, at: index) },
            onOpen: { selectedBoardID = board.id }
          )
        }

        SectionTitleView(title: "猜你喜欢", actionTitle: "换一批") {
          Task { await viewModel.reload() }
        }

        guessGrid
      }
      .padding(.bottom, 24)
    }
    .background(
      Group {
        ForEach(viewModel.boards) { board in
          NavigationLink(
            destination: BoardDetailView(
              service: boardService,
              source: board.source,
              bangid: board.bangid,
              title: board.name,
              playback: playback
            ),
            tag: board.id,
            selection: $selectedBoardID
          ) {
            EmptyView()
          }
        }
      }
    )
    .navigationBarHidden(true)
    .task {
      if let source = account.boundSource {
        contentSource = source
      }
      await viewModel.updateSource(contentSource)
      await viewModel.loadIfNeeded()
    }
    .onChange(of: contentSource) { value in
      Task { await viewModel.updateSource(value) }
    }
    .onChange(of: account.boundSource) { value in
      guard let value, HomeViewModel.supportedSources.contains(value) else { return }
      contentSource = value
    }
    .alert("出错了", isPresented: Binding(
      get: { viewModel.errorMessage != nil },
      set: { if !$0 { viewModel.errorMessage = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
    .sheet(isPresented: $showCreatePlaylist) {
      PlaylistNameSheet(title: "新建歌单", commitTitle: "创建") { name in
        library.createPlaylist(name: name)
      }
    }
  }

  private var header: some View {
    HStack(spacing: 10) {
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 14, weight: .medium))
          .foregroundColor(LxTheme.faint)

        ZStack(alignment: .leading) {
          if searchText.isEmpty {
            Text("搜索歌曲、歌手、歌单")
              .font(.system(size: 15))
              .foregroundColor(LxTheme.faint)
          }
          TextField("", text: $searchText)
            .font(.system(size: 15))
            .foregroundColor(LxTheme.text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .onSubmit { onSearch(searchText) }
        }

        if !searchText.isEmpty {
          Button {
            searchText = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 14))
              .foregroundColor(LxTheme.faint)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 11)
      .background(Color.white.opacity(0.06))
      .clipShape(Capsule())
      .overlay(Capsule().stroke(LxTheme.line, lineWidth: 1))

      AvatarBadge(text: "动", action: onProfile)
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 8)
    .padding(.bottom, 6)
  }

  private var quickEntries: some View {
    HStack(spacing: 6) {
      QuickEntryButton(
        title: "每日推荐",
        systemImage: "calendar",
        colors: [LxTheme.violet, Color(hex: 0x6366F1)]
      ) {
        playDaily()
      }
      QuickEntryButton(
        title: "私人漫游",
        systemImage: "flame.fill",
        colors: [Color(hex: 0xF97316), Color(hex: 0xFACC15)]
      ) {
        startRoaming()
      }
      QuickEntryButton(
        title: "排行榜",
        systemImage: "dot.radiowaves.left.and.right",
        colors: [Color(hex: 0x3B82F6), Color(hex: 0x06B6D4)],
        action: onLeaderboard
      )
      QuickEntryButton(
        title: "歌单广场",
        systemImage: "square.grid.2x2.fill",
        colors: [Color(hex: 0x10B981), LxTheme.cyan],
        action: onSongListPlaza
      )
    }
    .padding(.horizontal, 14)
    .padding(.top, 2)
  }

  private var sectionHeader: some View {
    HStack(spacing: 8) {
      Text(homeTab.title)
        .font(.system(size: 16.5, weight: .semibold))
        .foregroundColor(LxTheme.text)
        .lineLimit(1)

      Spacer(minLength: 2)

      HStack(spacing: 2) {
        ForEach(HomeTab.allCases) { item in
          Button {
            homeTab = item
          } label: {
            Text(item.shortTitle)
              .font(.system(size: 11.5, weight: homeTab == item ? .semibold : .regular))
              .foregroundColor(homeTab == item ? .white : LxTheme.dim)
              .padding(.horizontal, 9)
              .frame(height: 26)
              .background(Group {
                if homeTab == item {
                  Capsule().fill(LxTheme.gradient)
                }
              })
              .clipShape(Capsule())
          }
          .buttonStyle(.plain)
        }
      }
      .padding(2)
      .background(LxTheme.fill)
      .clipShape(Capsule())

      tabAction
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.top, 22)
    .padding(.bottom, 12)
  }

  @ViewBuilder
  private var tabAction: some View {
    switch homeTab {
    case .featured:
      Button {
        onSongListPlaza()
      } label: {
        actionLabel("更多")
      }
      .buttonStyle(.plain)
    case .favorites:
      NavigationLink {
        UserPlaylistDetailView(playlistID: UserLibraryStore.loveID, playback: playback)
      } label: {
        actionLabel("全部")
      }
      .buttonStyle(.plain)
    case .playlists:
      Button {
        showCreatePlaylist = true
      } label: {
        actionLabel("新建")
      }
      .buttonStyle(.plain)
    }
  }

  private func actionLabel(_ title: String) -> some View {
    HStack(spacing: 1) {
      Text(title)
        .font(.system(size: 11.5))
      Image(systemName: "chevron.right")
        .font(.system(size: 9, weight: .semibold))
    }
    .foregroundColor(LxTheme.faint)
    .frame(minWidth: 34)
  }

  @ViewBuilder
  private var tabContent: some View {
    switch homeTab {
    case .featured:
      featuredRow
    case .favorites:
      favoritesRow
    case .playlists:
      playlistsRow
    }
  }

  private var featuredRow: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(alignment: .top, spacing: 12) {
        if viewModel.featured.isEmpty {
          ForEach(0..<3, id: \.self) { index in
            SongListCard(list: Self.placeholderList(index))
              .frame(width: 128)
              .redacted(reason: viewModel.isLoading ? .placeholder : [])
          }
        } else {
          ForEach(Array(viewModel.featured.prefix(8))) { list in
            NavigationLink {
              SongListDetailView(
                service: songListService,
                source: list.source,
                id: list.id,
                title: list.name,
                cover: list.img,
                playback: playback
              )
            } label: {
              SongListCard(list: list)
                .frame(width: 128)
            }
            .buttonStyle(.plain)
          }
        }
      }
      .padding(.horizontal, LxTheme.pagePadding)
      .padding(.bottom, 4)
    }
  }

  private var favoritesRow: some View {
    Group {
      if library.lovedSongs.isEmpty {
        Button {
          homeTab = .featured
        } label: {
          tabEmptyCard(
            icon: "heart",
            title: "还没有收藏的歌曲",
            message: "在歌曲菜单中收藏，之后会出现在这里"
          )
        }
        .buttonStyle(.plain)
      } else {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(alignment: .top, spacing: 12) {
            ForEach(Array(library.lovedSongs.prefix(12))) { song in
              Button {
                playback.playSingle(song)
              } label: {
                VStack(alignment: .leading, spacing: 7) {
                  CoverImage(url: song.picUrl, size: 112, radius: 14, seed: song.id)
                  Text(song.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(LxTheme.text)
                    .lineLimit(1)
                  Text(song.singer)
                    .font(.system(size: 10.5))
                    .foregroundColor(LxTheme.faint)
                    .lineLimit(1)
                }
                .frame(width: 112, alignment: .leading)
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.horizontal, LxTheme.pagePadding)
          .padding(.bottom, 4)
        }
      }
    }
  }

  private var playlistsRow: some View {
    Group {
      if library.userPlaylists.isEmpty {
        Button {
          showCreatePlaylist = true
        } label: {
          tabEmptyCard(
            icon: "music.note.list",
            title: "还没有自建歌单",
            message: "点这里创建一个新歌单"
          )
        }
        .buttonStyle(.plain)
      } else {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(alignment: .top, spacing: 12) {
            ForEach(library.userPlaylists) { playlist in
              NavigationLink {
                UserPlaylistDetailView(playlistID: playlist.id, playback: playback)
              } label: {
                VStack(alignment: .leading, spacing: 7) {
                  ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                      .fill(LxTheme.gradient)
                    Image(systemName: "music.note.list")
                      .font(.system(size: 30, weight: .semibold))
                      .foregroundColor(.white.opacity(0.9))
                  }
                  .frame(width: 112, height: 112)

                  Text(playlist.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(LxTheme.text)
                    .lineLimit(1)
                  Text("\(playlist.songs.count) 首歌曲")
                    .font(.system(size: 10.5))
                    .foregroundColor(LxTheme.faint)
                }
                .frame(width: 112, alignment: .leading)
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.horizontal, LxTheme.pagePadding)
          .padding(.bottom, 4)
        }
      }
    }
  }

  private func tabEmptyCard(icon: String, title: String, message: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .font(.system(size: 18, weight: .semibold))
        .foregroundColor(LxTheme.cyan)
        .frame(width: 44, height: 44)
        .background(LxTheme.fill)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.system(size: 13.5, weight: .medium))
          .foregroundColor(LxTheme.text)
        Text(message)
          .font(.system(size: 11))
          .foregroundColor(LxTheme.faint)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, LxTheme.pagePadding)
    .padding(.vertical, 14)
    .background(LxTheme.surface)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .stroke(LxTheme.line, lineWidth: 1)
    )
    .padding(.horizontal, LxTheme.pagePadding)
  }

  private var guessGrid: some View {
    let lists = viewModel.moreLists.isEmpty
      ? Array(viewModel.featured.prefix(6))
      : viewModel.moreLists

    return LazyVGrid(
      columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
      alignment: .leading,
      spacing: 16
    ) {
      ForEach(lists) { list in
        NavigationLink {
          SongListDetailView(
            service: songListService,
            source: list.source,
            id: list.id,
            title: list.name,
            cover: list.img,
            playback: playback
          )
        } label: {
          SongListCard(list: list)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, LxTheme.pagePadding)
  }

  private func play(board: OnlineBoard, at index: Int) {
    let songs = viewModel.songs(for: board)
    guard songs.indices.contains(index) else { return }
    playback.playSingle(MusicInfo(onlineSong: songs[index]))
  }

  private func playDaily() {
    if let board = viewModel.boards.first {
      let songs = viewModel.songs(for: board)
      if !songs.isEmpty {
        playback.playMode = .sequence
        playback.play(queue: songs.map(MusicInfo.init(onlineSong:)), startingAt: 0)
        return
      }
    }
    onLeaderboard()
  }

  private func startRoaming() {
    let songs = viewModel.roamingSongs
    guard !songs.isEmpty else {
      onLeaderboard()
      return
    }
    playback.playMode = .shuffle
    playback.play(
      queue: songs.map(MusicInfo.init(onlineSong:)),
      startingAt: Int.random(in: 0..<songs.count)
    )
  }

  private static func placeholderList(_ index: Int) -> OnlineSongList {
    let names = ["极光之城 · 电子氛围精选", "夜航星 · 深夜航线", "星河入梦 · 华语慢歌"]
    return OnlineSongList(
      raw: [
        "id": .string("placeholder-\(index)"),
        "name": .string(names[index % names.count]),
        "author": .string("动听编辑部"),
        "source": .string("kw"),
      ],
      fallbackSource: "kw"
    )
  }
}

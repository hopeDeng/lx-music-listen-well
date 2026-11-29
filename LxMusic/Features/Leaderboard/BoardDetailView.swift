import SwiftUI

struct BoardDetailView: View {
  @StateObject private var viewModel: BoardDetailViewModel
  @ObservedObject var playback: PlaybackController
  private let board: OnlineBoard

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var detailChrome: DetailChromeState
  @Environment(\.dismiss) private var dismiss

  @State private var keyword = ""
  @State private var chromeID: UUID?

  private var displayedSongs: [OnlineSong] {
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return viewModel.songs }
    let lower = text.lowercased()
    return viewModel.songs.filter { song in
      song.name.lowercased().contains(lower)
        || song.singer.lowercased().contains(lower)
        || (song.albumName?.lowercased().contains(lower) ?? false)
    }
  }

  init(service: OnlineBoardProviding, board: OnlineBoard, playback: PlaybackController) {
    self.board = board
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: BoardDetailViewModel(service: service, source: board.source, bangid: board.bangid)
    )
  }

  var body: some View {
    VStack(spacing: 0) {
      fixedHeader
      searchBar
      OnlineListView(
        songs: displayedSongs,
        status: viewModel.listStatus,
        playback: playback,
        onLoadMore: { Task { await viewModel.loadMore() } },
        onRefresh: { Task { await viewModel.load() } },
        showsBuiltInHeader: false
      )
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .navigationBarHidden(true)
    .onAppear {
      chromeID = detailChrome.push(title: board.name, onBack: { dismiss() })
    }
    .onDisappear {
      if let chromeID { detailChrome.remove(id: chromeID) }
      chromeID = nil
    }
    .task {
      if viewModel.songs.isEmpty { await viewModel.load() }
    }
  }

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
      if !keyword.isEmpty {
        Button {
          keyword = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font-label"))
        }
        .buttonStyle(.plain)
      }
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

  private var fixedHeader: some View {
    HStack(alignment: .top, spacing: 8) {
      CoverArt(url: nil, seed: board.id, radius: 4)
        .frame(width: 76, height: 76)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
      VStack(alignment: .leading, spacing: 4) {
        Text(board.name)
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-font-label"))
          .lineLimit(2)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .topLeading)
        Spacer(minLength: 0)
        HStack(spacing: 8) {
          playAllButton
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(height: 76)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(themeManager.color("c-content-background"))
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  private var playAllButton: some View {
    Button {
      guard !viewModel.songs.isEmpty else { return }
      playback.play(
        queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
        startingAt: 0
      )
    } label: {
      HStack(spacing: 4) {
        Image(systemName: "play.fill")
          .font(.system(size: 10, weight: .bold))
        Text(i18n.t("play_all"))
          .font(.system(size: 12, weight: .semibold))
          .lineLimit(1)
      }
      .foregroundColor(themeManager.color("c-font"))
      .padding(.horizontal, 10)
      .frame(height: 32)
      .background(themeManager.color("c-content-background"))
      .clipShape(Capsule())
      .overlay(
        Capsule().stroke(themeManager.color("c-border-background"), lineWidth: 1)
      )
    }
    .buttonStyle(.plain)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return BoardDetailView(
    service: container.onlineService,
    board: OnlineBoard(raw: ["name": .string("热歌榜"), "bangid": .string("16")], fallbackSource: "kw"),
    playback: container.playback
  )
  .previewEnvironment(container)
}

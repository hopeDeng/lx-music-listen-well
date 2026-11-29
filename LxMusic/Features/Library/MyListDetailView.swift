import SwiftUI

struct MyListDetailView: View {
  static let recentID = "__recent__"

  let id: String
  let title: String
  let description: String
  let cover: String?
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var detailChrome: DetailChromeState
  @Environment(\.dismiss) private var dismiss

  @State private var keyword = ""
  @State private var chromeID: UUID?

  private var songs: [MusicInfo] {
    if id == Self.recentID { return library.recent }
    return library.playlist(id: id)?.songs ?? []
  }

  private var displayedSongs: [MusicInfo] {
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return songs }
    return ListMusicSearchOverlay.filter(songs, keyword: text)
  }

  var body: some View {
    VStack(spacing: 0) {
      fixedHeader
      searchBar
      OnlineListView(
        songs: displayedSongs.map(OnlineSong.init(musicInfo:)),
        status: .end,
        playback: playback,
        listID: id == Self.recentID ? nil : id,
        showsBuiltInHeader: false
      )
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .navigationBarHidden(true)
    .onAppear {
      chromeID = detailChrome.push(title: title, onBack: { dismiss() })
    }
    .onDisappear {
      if let chromeID { detailChrome.remove(id: chromeID) }
      chromeID = nil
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
      CoverArt(url: cover, seed: id, radius: 4)
        .frame(width: 76, height: 76)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
      VStack(alignment: .leading, spacing: 4) {
        Text(description)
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
      guard !songs.isEmpty else { return }
      playback.play(queue: songs, startingAt: 0, listID: id)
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
  return MyListDetailView(
    id: UserLibraryStore.loveID,
    title: "我的收藏",
    description: "共 0 首歌曲",
    cover: nil,
    playback: container.playback
  )
  .previewEnvironment(container)
}

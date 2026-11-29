import SwiftUI

struct MyListCard: Identifiable {
  struct Kind {
    let listID: String
  }

  let id: String
  let title: String
  let description: String
  let cover: String?
  let songs: [MusicInfo]
  let kind: Kind
}

struct MyListCardGrid: View {
  @Binding var selection: String?
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  private let minWidth: CGFloat = 110
  private let gap: CGFloat = 20

  var body: some View {
    GeometryReader { geometry in
      let row = rowInfo(width: geometry.size.width)
      ScrollView(showsIndicators: false) {
        LazyVGrid(
          columns: Array(
            repeating: GridItem(.fixed(row.itemWidth), spacing: 0, alignment: .top),
            count: row.num
          ),
          alignment: .leading,
          spacing: 0
        ) {
          ForEach(cards) { card in
            NavigationLink(
              destination: MyListDetailView(
                id: card.kind.listID,
                title: card.title,
                description: card.description,
                cover: card.cover,
                playback: playback
              ),
              tag: card.id,
              selection: $selection
            ) {
              cardView(card)
                .frame(width: row.itemWidth)
            }
            .buttonStyle(.plain)
          }
          ForEach(0..<blankCount(num: row.num), id: \.self) { _ in
            Color.clear
              .frame(width: row.itemWidth, height: 1)
          }
        }
        .padding(.horizontal, 10)
      }
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
  }

  private var cards: [MyListCard] {
    let love = library.loveList
    var result = [
      MyListCard(
        id: love.id,
        title: i18n.t("list_name_love"),
        description: i18n.t("list_love_desc", ["count": "\(love.songs.count)"]),
        cover: firstSongCover(love.songs),
        songs: love.songs,
        kind: .init(listID: love.id)
      ),
      MyListCard(
        id: MyListDetailView.recentID,
        title: i18n.t("list_name_recent"),
        description: i18n.t("list_recent_desc"),
        cover: firstSongCover(library.recent),
        songs: library.recent,
        kind: .init(listID: MyListDetailView.recentID)
      )
    ]
    result += library.userPlaylists.map { playlist in
      MyListCard(
        id: playlist.id,
        title: playlist.name,
        description: i18n.t("list_song_count_desc", ["count": "\(playlist.songs.count)"]),
        cover: firstSongCover(playlist.songs),
        songs: playlist.songs,
        kind: .init(listID: playlist.id)
      )
    }
    return result
  }

  private func firstSongCover(_ songs: [MusicInfo]) -> String? {
    songs.first?.picUrl
  }

  private func rowInfo(width: CGFloat) -> (num: Int, itemWidth: CGFloat) {
    guard width > gap else { return (2, max((width - gap) / 2, 0)) }
    var n = width / (minWidth + gap)
    if n > 10 { n = 10 }
    let computedItemWidth = floor((width - gap) / n)
    guard computedItemWidth > 0 else { return (2, (width - gap) / 2) }
    let num = max(Int(floor(width / computedItemWidth)), 2)
    return (num, (width - gap) / CGFloat(num))
  }

  private func blankCount(num: Int) -> Int {
    guard num > 0 else { return 0 }
    return (num - cards.count % num) % num
  }

  private func cardView(_ card: MyListCard) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      CoverArt(url: card.cover, seed: card.id, radius: 4)
        .shadow(color: Color.black.opacity(0.2), radius: 1.41, x: 0, y: 1)
      Text(card.title)
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(card.description)
        .font(.system(size: 11))
        .foregroundColor(themeManager.color("c-font-label"))
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(10)
    .contentShape(Rectangle())
  }
}

#Preview {
  let container = PreviewContainer.make()
  return MyListCardGrid(selection: .constant(nil), playback: container.playback)
    .previewEnvironment(container)
}

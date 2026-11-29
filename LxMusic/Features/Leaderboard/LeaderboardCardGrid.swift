import SwiftUI

struct LeaderboardCardGrid: View {
  @ObservedObject var viewModel: LeaderboardViewModel
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var settings: LxSettings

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
          ForEach(viewModel.boards) { board in
            NavigationLink(
              destination: BoardDetailView(
                service: viewModel.service,
                board: board,
                playback: playback
              )
            ) {
              card(board)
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
      .refreshable {
        await viewModel.load()
      }
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
  }

  private func card(_ board: OnlineBoard) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      CoverArt(url: nil, seed: board.id, radius: 4)
        .shadow(color: Color.black.opacity(0.2), radius: 1.41, x: 0, y: 1)
      Text(board.name)
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(i18n.t("source_\(settings.string("common.sourceNameType"))_\(board.source)"))
        .font(.system(size: 11))
        .foregroundColor(themeManager.color("c-font-label"))
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(10)
    .contentShape(Rectangle())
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
    return (num - viewModel.boards.count % num) % num
  }
}

#Preview {
  let container = PreviewContainer.make()
  return LeaderboardCardGrid(
    viewModel: LeaderboardViewModel(service: container.onlineService),
    playback: container.playback
  )
  .previewEnvironment(container)
}

import SwiftUI

struct LeaderboardView: View {
  @ObservedObject var viewModel: LeaderboardViewModel
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    VStack(spacing: 0) {
      LeaderboardCardGrid(viewModel: viewModel, playback: playback)
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .navigationBarHidden(true)
    .task {
      await viewModel.activate()
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return LeaderboardView(
    viewModel: LeaderboardViewModel(
      service: PreviewFakeBoardService(),
      defaults: UserDefaults(suiteName: "preview.leaderboard")!
    ),
    playback: container.playback
  )
  .previewEnvironment(container)
}

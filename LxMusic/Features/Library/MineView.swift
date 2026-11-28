import SwiftUI

struct MineView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController

  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var themeManager: LxThemeManager

  @State private var selectedCardID: String?

  var jumpRequest: Int = 0

  init(container: AppContainer, playback: PlaybackController, jumpRequest: Int = 0) {
    self.container = container
    self.playback = playback
    self.jumpRequest = jumpRequest
  }

  var body: some View {
    VStack(spacing: 0) {
      MyListCardGrid(selection: $selectedCardID, playback: playback)
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .navigationBarHidden(true)
    .onChange(of: jumpRequest) { _ in
      jumpToCurrentList()
    }
  }

  private func jumpToCurrentList() {
    guard let current = playback.current else { return }
    if let listID = playback.currentListID,
       library.playlist(id: listID) != nil {
      selectedCardID = listID
      return
    }
    if library.recent.contains(where: { $0.id == current.id && $0.source == current.source }) {
      selectedCardID = MyListDetailView.recentID
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return MineView(container: container, playback: container.playback)
    .previewEnvironment(container)
}

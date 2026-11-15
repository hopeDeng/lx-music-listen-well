import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @StateObject private var library: LibraryViewModel

  init(container: AppContainer) {
    self.container = container
    _library = StateObject(wrappedValue: LibraryViewModel(container: container))
  }

  var body: some View {
    NavigationView {
      LibraryView(viewModel: library)
        .navigationTitle("歌单")
        .toolbar {
          NavigationLink(destination: SettingsView(
            container: container,
            sourceManager: container.sourceManager
          )) {
            Image(systemName: "gearshape")
          }
        }
    }
    .safeAreaInset(edge: .bottom) {
      MiniPlayerView(player: container.player)
    }
    .task {
      await library.loadScript()
    }
  }
}

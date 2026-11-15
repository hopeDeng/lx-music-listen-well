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
    }
    .task {
      await library.loadScript()
    }
  }
}

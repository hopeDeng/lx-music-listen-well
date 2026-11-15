import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer

  var body: some View {
    NavigationView {
      Text("LxMusic")
        .navigationTitle("歌单")
    }
  }
}

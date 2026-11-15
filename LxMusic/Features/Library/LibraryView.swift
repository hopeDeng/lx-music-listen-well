import SwiftUI

struct LibraryView: View {
  @ObservedObject var viewModel: LibraryViewModel

  var body: some View {
    List(viewModel.songs) { song in
      Button {
        Task { await viewModel.play(song) }
      } label: {
        HStack {
          VStack(alignment: .leading, spacing: 4) {
            Text(song.name)
              .foregroundColor(.primary)
            Text(song.singer)
              .font(.caption)
              .foregroundColor(.secondary)
          }
          Spacer()
          if viewModel.loadingSongID == song.id {
            ProgressView()
          }
        }
      }
    }
    .alert("出错了", isPresented: Binding(
      get: { viewModel.errorMessage != nil },
      set: { if !$0 { viewModel.errorMessage = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
  }
}

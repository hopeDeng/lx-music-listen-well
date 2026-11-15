import SwiftUI

struct LeaderboardView: View {
  @ObservedObject var viewModel: LeaderboardViewModel
  @ObservedObject var playback: PlaybackController

  var body: some View {
    List {
      Section {
        Picker("平台", selection: Binding(
          get: { viewModel.source },
          set: { value in Task { await viewModel.selectSource(value) } }
        )) {
          ForEach(LeaderboardViewModel.sources, id: \.self) { source in
            Text(sourceName(source)).tag(source)
          }
        }
        .pickerStyle(.menu)
      }

      Section("榜单") {
        ForEach(viewModel.boards) { board in
          NavigationLink {
            BoardDetailView(
              service: viewModel.service,
              source: board.source,
              bangid: board.bangid,
              title: board.name,
              playback: playback
            )
          } label: {
            HStack {
              Image(systemName: "chart.bar.fill")
                .foregroundColor(.accentColor)
              Text(board.name)
            }
          }
        }
        if !viewModel.isLoading, viewModel.boards.isEmpty {
          Text("暂无榜单数据")
            .foregroundColor(.secondary)
        }
      }

      if viewModel.isLoading {
        Section {
          HStack {
            Spacer()
            ProgressView()
            Spacer()
          }
        }
      }
    }
    .navigationTitle("排行榜")
    .task {
      if viewModel.boards.isEmpty { await viewModel.load() }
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

  private func sourceName(_ id: String) -> String {
    SearchViewModel.platforms.first { $0.id == id }?.name ?? id
  }
}

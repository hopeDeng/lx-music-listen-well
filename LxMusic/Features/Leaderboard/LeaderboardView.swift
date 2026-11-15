import SwiftUI

struct LeaderboardView: View {
  @ObservedObject var viewModel: LeaderboardViewModel
  @ObservedObject var playback: PlaybackController

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        platformChips
          .padding(.vertical, 10)

        LazyVStack(spacing: 0) {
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
              boardRow(board)
            }
            .buttonStyle(.plain)
            Divider().padding(.leading, 84)
          }
        }
        .padding(.horizontal, LxTheme.pagePadding)

        if viewModel.isLoading {
          LoadingRow()
        }

        if !viewModel.isLoading, viewModel.boards.isEmpty {
          EmptyStateView(systemImage: "chart.bar", title: "暂无榜单数据")
        }
      }
      .padding(.bottom, 16)
    }
    .background(LxTheme.groupedBackground.ignoresSafeArea())
    .navigationTitle("排行榜")
    .navigationBarTitleDisplayMode(.inline)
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

  private var platformChips: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(LeaderboardViewModel.sources, id: \.self) { source in
          Button {
            Task { await viewModel.selectSource(source) }
          } label: {
            Chip(
              title: sourceName(source),
              selected: viewModel.source == source
            )
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, LxTheme.pagePadding)
    }
  }

  private func boardRow(_ board: OnlineBoard) -> some View {
    HStack(spacing: 12) {
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .fill(
          LinearGradient(
            colors: [LxTheme.red.opacity(0.85), LxTheme.red.opacity(0.35)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
        .frame(width: 56, height: 56)
        .overlay(
          Image(systemName: "chart.bar.fill")
            .font(.system(size: 22))
            .foregroundColor(.white)
        )
      Text(board.name)
        .font(.system(size: 16))
        .foregroundColor(.primary)
        .lineLimit(2)
      Spacer(minLength: 0)
      Image(systemName: "chevron.right")
        .font(.system(size: 12))
        .foregroundColor(.secondary)
    }
    .padding(.vertical, 8)
    .contentShape(Rectangle())
  }

  private func sourceName(_ id: String) -> String {
    SearchViewModel.platforms.first { $0.id == id }?.name ?? id
  }
}

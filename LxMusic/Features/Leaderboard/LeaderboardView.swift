import SwiftUI

struct LeaderboardView: View {
  @ObservedObject var viewModel: LeaderboardViewModel
  @ObservedObject var playback: PlaybackController

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(spacing: 0) {
        HStack(spacing: 12) {
          NavBackButton()
          Text("排行榜")
            .font(.system(size: 23, weight: .bold))
            .foregroundColor(LxTheme.text)
          Spacer()
          RoundIconButton(systemImage: "arrow.clockwise") {
            Task { await viewModel.load() }
          }
        }
        .padding(.horizontal, LxTheme.pagePadding)
        .padding(.top, 6)
        .padding(.bottom, 12)

        platformChips
          .padding(.bottom, 14)

        LazyVStack(spacing: 12) {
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
              boardCard(board)
            }
            .buttonStyle(.plain)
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
      .padding(.bottom, 24)
    }
    .background(LxTheme.glow.ignoresSafeArea())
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

  private func boardCard(_ board: OnlineBoard) -> some View {
    HStack(spacing: 13) {
      ZStack {
        LxTheme.placeholderGradient(for: board.id)
        LinearGradient(
          colors: [Color.white.opacity(0.3), .clear],
          startPoint: .topLeading,
          endPoint: .center
        )
        Image(systemName: "chart.bar.fill")
          .font(.system(size: 18, weight: .semibold))
          .foregroundColor(.white.opacity(0.9))
      }
      .frame(width: 48, height: 48)
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

      VStack(alignment: .leading, spacing: 4) {
        Text(board.name)
          .font(.system(size: 14.5, weight: .semibold))
          .foregroundColor(LxTheme.text)
          .lineLimit(1)
        Text("实时榜单 · \(sourceName(board.source))")
          .font(.system(size: 11))
          .foregroundColor(LxTheme.faint)
      }

      Spacer(minLength: 0)

      Image(systemName: "chevron.right")
        .font(.system(size: 12, weight: .semibold))
        .foregroundColor(LxTheme.faint)
    }
    .lxCard()
  }

  private func sourceName(_ id: String) -> String {
    SearchViewModel.platforms.first { $0.id == id }?.name ?? id
  }
}

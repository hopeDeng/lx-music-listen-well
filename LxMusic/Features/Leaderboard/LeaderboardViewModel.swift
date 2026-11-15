import Foundation

@MainActor
final class LeaderboardViewModel: ObservableObject {
  @Published private(set) var source = "kw"
  @Published private(set) var boards: [OnlineBoard] = []
  @Published private(set) var isLoading = false
  @Published var errorMessage: String?

  static let sources = ["kw", "kg", "tx", "wy", "mg"]

  let service: OnlineBoardProviding
  private var cache: [String: OnlineBoardListResult] = [:]

  init(service: OnlineBoardProviding) {
    self.service = service
  }

  func load() async {
    await load(source: source)
  }

  func selectSource(_ source: String) async {
    guard source != self.source else { return }
    self.source = source
    boards = []
    await load(source: source)
  }

  private func load(source: String) async {
    if let cached = cache[source] {
      boards = cached.list
      errorMessage = nil
      return
    }
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    do {
      let result = try await service.boards(source: source)
      cache[source] = result
      guard source == self.source else { return }
      boards = result.list
    } catch {
      guard source == self.source else { return }
      errorMessage = error.localizedDescription
    }
  }
}

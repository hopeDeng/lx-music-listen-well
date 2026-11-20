import Foundation

@MainActor
final class SleepTimer: ObservableObject {
  static let options = [5, 10, 15, 30, 45, 60]

  @Published private(set) var remaining: TimeInterval?
  @Published private(set) var endDate: Date?

  var onFire: (() -> Void)?

  private var timer: Timer?
  private let now: () -> Date

  init(now: @escaping () -> Date = Date.init) {
    self.now = now
  }

  var isActive: Bool { remaining != nil }

  var remainingText: String {
    guard let remaining else { return "" }
    let total = max(0, Int(ceil(remaining)))
    return String(format: "%02d:%02d", total / 60, total % 60)
  }

  func start(minutes: Int) {
    stopTimer()
    guard minutes > 0 else { return }
    let end = now().addingTimeInterval(TimeInterval(minutes * 60))
    endDate = end
    remaining = end.timeIntervalSince(now())
    timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.tick() }
    }
    RunLoop.main.add(timer!, forMode: .common)
  }

  func cancel() {
    stopTimer()
    remaining = nil
    endDate = nil
  }

  func tick() {
    guard let endDate else { return }
    let left = endDate.timeIntervalSince(now())
    if left <= 0 {
      stopTimer()
      self.endDate = nil
      remaining = nil
      onFire?()
    } else {
      remaining = left
    }
  }

  private func stopTimer() {
    timer?.invalidate()
    timer = nil
  }
}

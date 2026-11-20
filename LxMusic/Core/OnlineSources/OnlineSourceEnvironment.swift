import SwiftUI

private struct OnlineSourceServiceKey: EnvironmentKey {
  static let defaultValue: OnlineSourceService? = nil
}

extension EnvironmentValues {
  var onlineSourceService: OnlineSourceService? {
    get { self[OnlineSourceServiceKey.self] }
    set { self[OnlineSourceServiceKey.self] = newValue }
  }
}

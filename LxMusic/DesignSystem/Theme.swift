import SwiftUI

enum LxTheme {
  static let red = Color(red: 0.925, green: 0.255, blue: 0.255)
  static let cornerRadius: CGFloat = 12
  static let coverRadius: CGFloat = 8
  static let pagePadding: CGFloat = 16
  static let rowSpacing: CGFloat = 12

  static let secondaryBackground = Color(.secondarySystemBackground)
  static let groupedBackground = Color(.systemGroupedBackground)
}

extension View {
  func lxPagePadding() -> some View {
    padding(.horizontal, LxTheme.pagePadding)
  }
}

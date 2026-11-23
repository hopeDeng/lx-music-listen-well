import SwiftUI

struct BrandMark: View {
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    HStack(spacing: 12) {
      Image("logo.media")
        .renderingMode(.template)
        .resizable()
        .scaledToFit()
        .frame(width: 28, height: 28)
      Text(Self.title(suffix: i18n.t("app_name_suffix"), name: i18n.t("app_name")))
        .font(.system(size: 28, weight: .bold))
    }
    .foregroundColor(themeManager.color("c-primary-dark-100-alpha-300"))
  }

  static func title(suffix: String, name: String) -> String {
    "\(suffix) · \(name)"
  }
}

#Preview {
  let container = PreviewContainer.make()
  return BrandMark()
    .previewEnvironment(container)
}

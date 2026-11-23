import SwiftUI

/// 复刻 M/components/PageContent.tsx:55-76：
/// dynamicBg 开启且有播放封面 → 模糊封面 + c-content-background 0.76 遮罩；
/// 否则主题 bg-image（hideBgDark 且暗色主题时隐藏）→ 现有渐变兜底。
struct LxScreenBackground: View {
  @ObservedObject var player: PlayerEngine
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    ZStack {
      themeManager.color("c-app-background").ignoresSafeArea()
      if settings.bool("theme.dynamicBg"),
         let url = player.current?.picUrl, !url.isEmpty,
         let parsed = URL(string: url) {
        AsyncImage(url: parsed) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
              .blur(radius: 18)
              .overlay(themeManager.color("c-content-background").opacity(0.76))
          }
        }
        .ignoresSafeArea()
      } else if let name = themeManager.active.bgImageName,
                !ThemeDecision.hideBackgroundImage(
                  isDarkTheme: themeManager.active.isDark,
                  hideBgDark: settings.bool("theme.hideBgDark")
                ),
                let image = UIImage(named: name) {
        Image(uiImage: image)
          .resizable().scaledToFill()
          .overlay(themeManager.color("c-main-background").opacity(0.5))
          .ignoresSafeArea()
      }
    }
  }
}

/// 复刻 M/store/theme/hook.ts useTextShadow + common/Text.tsx：
/// c-primary-dark-300-alpha-800 / offset(0.2,0.2) / radius 2。
struct LxFontShadow: ViewModifier {
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager

  func body(content: Content) -> some View {
    if settings.bool("theme.fontShadow") {
      content.shadow(
        color: themeManager.color("c-primary-dark-300-alpha-800"),
        radius: 2,
        x: 0.2,
        y: 0.2
      )
    } else {
      content
    }
  }
}

extension View {
  func lxFontShadow() -> some View { modifier(LxFontShadow()) }
}

#Preview("LxScreenBackground") {
  let container = PreviewContainer.make()
  return LxScreenBackground(player: container.player)
    .previewEnvironment(container)
}

#Preview("LxFontShadow") {
  let container = PreviewContainer.make()
  return Text("预览文字")
    .font(.system(size: 20, weight: .bold))
    .foregroundColor(LxTheme.text)
    .modifier(LxFontShadow())
    .previewEnvironment(container)
}

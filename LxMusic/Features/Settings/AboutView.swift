import SwiftUI

struct AboutView: View {
  @Environment(\.openURL) private var openURL

  /// 开发者抖音主页短链（v.douyin.com 支持 Universal Link，系统会直接唤起抖音 App）
  private let douyinProfileURL = URL(string: "https://v.douyin.com/21Iss9uLOKw/")!

  private var version: String {
    let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    return "\(short) (\(build))"
  }

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(spacing: 18) {
        appHeader

        card(title: "关于动听音悦") {
          Text("动听音悦是一款基于 LX Music 音源生态的 iOS 音乐播放器，支持多音源搜索播放、在线歌单与排行榜、滚动歌词与翻译、本地音乐、下载以及局域网数据同步。")
        }

        card(title: "为什么叫「动听音悦」") {
          Text("让每一段旋律都动听，让每一次聆听都悦耳。\n在忙碌的生活里，把喜欢的声音收进掌心。\n\nDongTingYinYue — music that moves you.")
        }

        followButton

        Text("本应用仅用于个人学习与研究，音乐内容版权归各平台与版权方所有。")
          .font(.system(size: 10.5))
          .foregroundColor(LxTheme.faint)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 30)
          .padding(.top, 6)
      }
      .padding(.horizontal, LxTheme.pagePadding)
      .padding(.top, 16)
      .padding(.bottom, 32)
    }
    .background(LxTheme.glow.ignoresSafeArea())
    .navigationTitle("关于")
    .navigationBarTitleDisplayMode(.inline)
  }

  private var appHeader: some View {
    VStack(spacing: 12) {
      Image("soundisle-logo")
        .resizable()
        .scaledToFit()
        .frame(width: 96, height: 96)
        .shadow(color: LxTheme.cyan.opacity(0.35), radius: 20, x: 0, y: 10)

      Text("动听音悦")
        .font(.system(size: 22, weight: .bold))
        .foregroundColor(LxTheme.text)

      Text("Listen Well · \(version)")
        .font(.system(size: 12))
        .foregroundColor(LxTheme.dim)
    }
    .padding(.bottom, 4)
  }

  private func card<Content: View>(
    title: String,
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.system(size: 14.5, weight: .semibold))
        .foregroundColor(LxTheme.text)
      content()
        .font(.system(size: 13))
        .foregroundColor(LxTheme.dim)
        .lineSpacing(4)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .lxCard()
  }

  private var followButton: some View {
    Button {
      openURL(douyinProfileURL)
    } label: {
      VStack(spacing: 12) {
        Text("关注开发者")
          .font(.system(size: 14.5, weight: .semibold))
          .foregroundColor(LxTheme.text)

        HStack(spacing: 5) {
          Image(systemName: "arrow.up.right.square")
            .font(.system(size: 12, weight: .semibold))
          Text("点击打开抖音主页，关注开发者")
            .font(.system(size: 12))
        }
        .foregroundColor(LxTheme.cyan)

          Image("douyin-code")
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
      }
      .frame(maxWidth: .infinity)
      .lxCard()
      .contentShape(Rectangle())
    }
    .buttonStyle(PressableCardStyle())
    .accessibilityLabel("关注开发者，打开抖音主页")
  }
}

private struct PressableCardStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .opacity(configuration.isPressed ? 0.85 : 1)
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return AboutView()
    .previewEnvironment(container)
}

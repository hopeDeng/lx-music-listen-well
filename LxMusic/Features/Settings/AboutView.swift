import SwiftUI

struct AboutView: View {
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

        donateCard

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
      ZStack {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
          .fill(
            LinearGradient(
              colors: [Color(hex: 0x5FD5C7), Color(hex: 0xFFB86B)],
              startPoint: .top,
              endPoint: .bottom
            )
          )
        Text("动")
          .font(.system(size: 46, weight: .bold))
          .foregroundColor(.white)
      }
      .frame(width: 96, height: 96)
      .shadow(color: LxTheme.cyan.opacity(0.35), radius: 20, x: 0, y: 10)

      Text("动听音悦")
        .font(.system(size: 22, weight: .bold))
        .foregroundColor(LxTheme.text)

      Text("DongTingYinYue · \(version)")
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

  private var donateCard: some View {
    VStack(spacing: 12) {
      Text("支持开发者")
        .font(.system(size: 14.5, weight: .semibold))
        .foregroundColor(LxTheme.text)

      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(
          LxTheme.line,
          style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
        )
        .frame(width: 168, height: 168)
        .overlay(
          VStack(spacing: 8) {
            Image(systemName: "qrcode")
              .font(.system(size: 38, weight: .light))
              .foregroundColor(LxTheme.faint)
            Text("打赏二维码占位")
              .font(.system(size: 11.5))
              .foregroundColor(LxTheme.faint)
          }
        )

      Text("如果这个应用帮到了你，欢迎请我喝杯咖啡。")
        .font(.system(size: 11.5))
        .foregroundColor(LxTheme.dim)
    }
    .frame(maxWidth: .infinity)
      .lxCard()
  }
}

#Preview {
  let container = PreviewContainer.make()
  return AboutView()
    .previewEnvironment(container)
}

import SwiftUI

/// 对照 Android navigation/components/PactModal.tsx：硬编码中文，不引 i18n。
/// 首启 fullScreenCover 不可滑掉；接受按钮 20s 倒计时；已同意态单「关闭」。
struct PactModal: View {
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager

  let onDismiss: () -> Void
  let onFirstAccept: () -> Void

  @State private var countdown = 20
  private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

  private var isAgreed: Bool { settings.bool("common.isAgreePact") }

  var body: some View {
    VStack(spacing: 0) {
      header
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          if !isAgreed {
            bold("在使用本软件前，你（使用者）需签署本协议才可继续使用！")
          }
          licenseParagraph
          para("词语约定：本协议中的“本项目”指 LX Music（洛雪音乐）移动版项目；“使用者”指签署本协议的使用者；“官方音乐平台”指对本项目内置的包括酷我、酷狗、咪咕等音乐源的官方平台统称；“版权数据”指包括但不限于图像、音频、名字等在内的他人拥有所属版权的数据。")
          bold("一、数据来源")
          para("1.1 本项目的数据来源原理是从各官方音乐平台的公开服务器中拉取数据（与未登录状态在官方平台 APP 获取的数据相同），经过对数据简单地筛选与合并后进行展示，因此本项目不对数据的准确性负责。")
          para("1.2 本项目本身没有获取某个音频数据的能力，本项目使用的在线音频数据来源来自软件设置内“自定义源”设置所选择的“源”返回的在线链接。例如播放某首歌，本项目所做的只是将希望播放的歌曲名、艺术家等信息传递给“源”，若“源”返回了一个链接，则本项目将认为这就是该歌曲的音频数据而进行使用，至于这是不是正确的音频数据本项目无法校验其准确性，所以使用本项目的过程中可能会出现希望播放的音频与实际播放的音频不对应或者无法播放的问题。")
          para("1.3 本项目的非官方平台数据（例如“我的列表”内列表）来自使用者本地系统或者使用者连接的同步服务，本项目不对这些数据的合法性、准确性负责。")
          bold("二、版权数据")
          copyrightParagraph
          bold("三、音乐平台别名")
          para("3.1 本项目内的官方音乐平台别名为本项目内对官方音乐平台的一个称呼，不包含恶意。如果官方音乐平台觉得不妥，可联系本项目更改或移除。")
          bold("四、资源使用")
          para("4.1 本项目内使用的部分包括但不限于字体、图片等资源来源于互联网。如果出现侵权可联系本项目移除。")
          bold("五、免责声明")
          para("5.1 由于使用本项目产生的包括由于本协议或由于使用或无法使用本项目而引起的任何性质的任何直接、间接、特殊、偶然或结果性损害（包括但不限于因商誉损失、停工、计算机故障或故障引起的损害赔偿，或任何及所有其他商业损害或损失）由使用者负责。")
          bold("六、使用限制")
          githubParagraph
          para("6.2 禁止在违反当地法律法规的情况下使用本项目，对于使用者在明知或不知当地法律法规不允许的情况下使用本项目所造成的任何违法违规行为由使用者承担，本项目不承担由此造成的任何直接、间接、特殊、偶然或结果性责任。")
          bold("七、版权保护")
          para("7.1 音乐平台不易，请尊重版权，支持正版。")
          bold("八、非商业性质")
          para("8.1 本项目仅用于对技术可行性的探索及研究，不接受任何商业（包括但不限于广告等）合作及捐赠。")
          bold("九、接受协议")
          para("9.1 若你使用了本项目，将代表你接受本协议。")
          para("* 若协议更新，恕不另行通知，可到开源地址查看。")
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      if !isAgreed {
        Text("若你（使用者）接受以上协议，请点击下面的“接受”按钮签署本协议；若不接受，请点击“不接受”后退出软件并清除本软件的所有数据。")
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-primary"))
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 15)
          .padding(.bottom, 8)
      }
      footer
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .interactiveDismissDisabled()
    .onReceive(tick) { _ in
      if !isAgreed, countdown > 0 { countdown -= 1 }
    }
  }

  // iOS18 模拟器禁用 NavigationView/.toolbar，纯 HStack header
  private var header: some View {
    HStack(spacing: 0) {
      Color.clear.frame(width: 44, height: 44)
      Text("许可协议")
        .font(.system(size: 18, weight: .medium))
        .foregroundColor(themeManager.color("c-font"))
        .frame(maxWidth: .infinity)
      Color.clear.frame(width: 44, height: 44)
    }
  }

  private var footer: some View {
    HStack(spacing: 15) {
      if isAgreed {
        button("关闭") { onDismiss() }
      } else {
        button("不接受") { exit(0) }
        button(countdown > 0 ? "接受（\(countdown)）" : "接受") { accept() }
          .disabled(countdown > 0)
          .opacity(countdown > 0 ? 0.5 : 1)
      }
    }
    .padding(.horizontal, 15)
    .padding(.bottom, 15)
  }

  private func accept() {
    settings.set("common.isAgreePact", true)
    onDismiss()
    onFirstAccept()
  }

  private func button(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 14, weight: .medium))
        .foregroundColor(themeManager.color("c-button-font"))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(themeManager.color("c-button-background"))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func para(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 14))
      .foregroundColor(themeManager.color("c-font"))
      .fixedSize(horizontal: false, vertical: true)
      .textSelection(.enabled)
  }

  private func bold(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 14, weight: .bold))
      .foregroundColor(themeManager.color("c-font"))
      .fixedSize(horizontal: false, vertical: true)
      .textSelection(.enabled)
  }

  private func linked(_ text: String, url: String) -> AttributedString {
    var s = AttributedString(text)
    s.link = URL(string: url)
    s.underlineStyle = .single
    s.foregroundColor = themeManager.color("c-primary")
    return s
  }

  private var licenseParagraph: some View {
    var s = AttributedString("本项目基于 ")
    s += linked("Apache License 2.0", url: "http://www.apache.org/licenses/LICENSE-2.0")
    s += AttributedString(" 许可证发行，以下协议是对于 Apache License 2.0 的补充，如有冲突，以以下协议为准。")
    return Text(s)
      .font(.system(size: 14))
      .foregroundColor(themeManager.color("c-font"))
      .fixedSize(horizontal: false, vertical: true)
      .textSelection(.enabled)
  }

  private var copyrightParagraph: some View {
    Text("2.1 使用本项目的过程中可能会产生版权数据。对于这些版权数据，本项目不拥有它们的所有权。为了避免侵权，使用者务必在 ")
      .font(.system(size: 14))
      .foregroundColor(themeManager.color("c-font"))
    + Text("24 小时内")
      .font(.system(size: 14, weight: .bold))
      .foregroundColor(themeManager.color("c-font"))
    + Text(" 清除使用本项目的过程中所产生的版权数据。")
      .font(.system(size: 14))
      .foregroundColor(themeManager.color("c-font"))
  }

  private var githubParagraph: some View {
    var s = AttributedString("6.1 本项目完全免费，且开源发布于 ")
    s += linked("GitHub", url: "https://github.com/lyswhut/lx-music-mobile#readme")
    s += AttributedString(" 面向全世界人用作对技术的学习交流，本项目不对项目内的技术可能存在违反当地法律法规的行为作保证。")
    return Text(s)
      .font(.system(size: 14))
      .foregroundColor(themeManager.color("c-font"))
      .fixedSize(horizontal: false, vertical: true)
      .textSelection(.enabled)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return PactModal(onDismiss: {}, onFirstAccept: {})
    .previewEnvironment(container)
}
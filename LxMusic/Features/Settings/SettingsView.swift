import SwiftUI

struct SettingsView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var sourceManager: ScriptSourceManager
  @EnvironmentObject private var appearance: AppearanceSettings

  @AppStorage("home.content.source") private var homeSource = "auto"

  @State private var alertTitle = ""
  @State private var alertMessage = ""
  @State private var showAlert = false
  @State private var apiURL = ""
  @State private var apiKey = ""
  @State private var quality = "auto"
  @State private var showSourceManager = false

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(spacing: 16) {
        section(title: "音源") {
          infoRow("首选音源", value: sourceManager.scriptName, tint: LxTheme.text)
          divider
          infoRow(
            "已启用音源",
            value: "\(container.scriptStore.enabledScripts.count) 个",
            tint: container.scriptStore.enabledScripts.isEmpty ? LxTheme.pink : LxTheme.cyan
          )
          divider
          infoRow(
            "状态",
            value: sourceManager.scriptError == nil ? "已就绪" : "异常",
            tint: sourceManager.scriptError == nil ? LxTheme.cyan : LxTheme.pink
          )
          divider
          Button {
            showSourceManager = true
          } label: {
            HStack(spacing: 6) {
              Image(systemName: "list.bullet")
              Text("管理音源…")
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(LxTheme.cyan)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          footnote("在音源管理页可导入多个 LX Music 音源脚本。勾选的音源按列表顺序尝试，首选失败时自动回退到后面的音源。")
        }

        section(title: "播放") {
          HStack {
            Text("音质")
              .font(.system(size: 14))
              .foregroundColor(LxTheme.text)
            Spacer()
            Picker("音质", selection: $quality) {
              Text("自动").tag("auto")
              Text("标准 128k").tag("128k")
              Text("较高 320k").tag("320k")
              Text("无损 FLAC").tag("flac")
              Text("Hi-Res").tag("flac24bit")
            }
            .pickerStyle(.menu)
            .accentColor(LxTheme.cyan)
            .onChange(of: quality) { value in
              sourceManager.updateQuality(value)
            }
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 8)
          footnote("实际音质取决于音源支持；所选音质不可用时会自动回退。")
        }

        section(title: "外观") {
          HStack {
            Text("主题")
              .font(.system(size: 14))
              .foregroundColor(LxTheme.text)
            Spacer()
            Picker("主题", selection: $appearance.theme) {
              ForEach(AppTheme.allCases) { theme in
                Text(theme.title).tag(theme)
              }
            }
            .pickerStyle(.menu)
            .accentColor(LxTheme.cyan)
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 8)
          footnote("跟随系统时会随设备外观自动切换亮色与暗色。")
        }

        section(title: "首页推荐") {
          HStack {
            Text("内容来源")
              .font(.system(size: 14))
              .foregroundColor(LxTheme.text)
            Spacer()
            Picker("内容来源", selection: $homeSource) {
              Text("自动").tag("auto")
              Text("酷我").tag("kw")
              Text("酷狗").tag("kg")
              Text("QQ").tag("tx")
              Text("网易").tag("wy")
              Text("咪咕").tag("mg")
            }
            .pickerStyle(.menu)
            .accentColor(LxTheme.cyan)
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 8)
          footnote("自动会使用默认推荐源，也可以固定为指定平台。修改后返回首页即可生效。")
        }

        section(title: "内置音源服务器") {
          VStack(spacing: 10) {
            darkField("服务器地址", text: $apiURL, keyboard: .URL)
            darkField("请求 Key（可选）", text: $apiKey, keyboard: .default)
            Button {
              sourceManager.updateServerOverride(apiURL: apiURL, apiKey: apiKey)
              show(title: "已保存", message: "内置音源将使用新的服务器地址重新加载。")
            } label: {
              Text("保存并重载")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(LxTheme.gradient)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
          }
          .padding(12)
          footnote("公共音源服务器可能随时失效。可填写自建的 LX Music API Server 地址；留空则使用脚本默认值。")
        }

        SyncSettingsSection(sync: container.sync)

        if let error = sourceManager.scriptError {
          section(title: "状态详情") {
            Text(error)
              .font(.system(size: 12))
              .foregroundColor(LxTheme.pink)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }

      }
      .padding(.horizontal, LxTheme.pagePadding)
      .padding(.top, 12)
      .padding(.bottom, 28)
    }
    .background(LxTheme.glow.ignoresSafeArea())
    .navigationTitle("设置")
    .navigationBarTitleDisplayMode(.inline)
    .alert(alertTitle, isPresented: $showAlert) {
      Button("好", role: .cancel) {}
    } message: {
      Text(alertMessage)
    }
    .sheet(isPresented: $showSourceManager) {
      SourceManagerView(store: container.scriptStore, manager: sourceManager)
    }
    .task {
      if apiURL.isEmpty { apiURL = sourceManager.apiURL }
      if apiKey.isEmpty { apiKey = sourceManager.apiKey }
      quality = sourceManager.preferredQuality
      await sourceManager.loadScript()
    }
  }

  private var divider: some View {
    Rectangle().fill(LxTheme.line).frame(height: 1)
  }

  private func section<Content: View>(
    title: String,
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(title)
        .font(.system(size: 12, weight: .medium))
        .foregroundColor(LxTheme.faint)
        .padding(.leading, 4)
      VStack(spacing: 0) {
        content()
      }
      .lxCard(padding: 0)
      .padding(.horizontal, 0)
    }
  }

  private func infoRow(_ title: String, value: String, tint: Color) -> some View {
    HStack {
      Text(title)
        .font(.system(size: 14))
        .foregroundColor(LxTheme.text)
      Spacer()
      Text(value)
        .font(.system(size: 13))
        .foregroundColor(tint)
        .lineLimit(1)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 14)
  }

  private func footnote(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 11))
      .foregroundColor(LxTheme.faint)
      .padding(.horizontal, 14)
      .padding(.bottom, 12)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func darkField(
    _ placeholder: String,
    text: Binding<String>,
    keyboard: UIKeyboardType
  ) -> some View {
    TextField(placeholder, text: text)
      .font(.system(size: 14))
      .foregroundColor(LxTheme.text)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .keyboardType(keyboard)
      .padding(.horizontal, 12)
      .padding(.vertical, 11)
      .background(LxTheme.fill)
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(LxTheme.line, lineWidth: 1)
      )
  }

  private func show(title: String, message: String) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
      alertTitle = title
      alertMessage = message
      showAlert = true
    }
  }
}

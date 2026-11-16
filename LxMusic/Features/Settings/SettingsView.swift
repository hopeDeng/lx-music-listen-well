import OSLog
import SwiftUI

private let logger = Logger(subsystem: "com.hopedeng.lxmusic", category: "import")

struct SettingsView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var sourceManager: ScriptSourceManager

  @State private var alertTitle = ""
  @State private var alertMessage = ""
  @State private var showAlert = false
  @State private var apiURL = ""
  @State private var apiKey = ""


  var body: some View {
    List {
      Section {
        HStack {
          Text("当前脚本")
          Spacer()
          Text(sourceManager.scriptName)
            .foregroundColor(.secondary)
        }
        HStack {
          Text("状态")
          Spacer()
          if let error = sourceManager.scriptError {
            Text("异常")
              .foregroundColor(LxTheme.red)
              .lineLimit(1)
          } else {
            Text("已就绪")
              .foregroundColor(.green)
          }
        }
        Button("导入脚本…") {
          DocumentPickerPresenter.shared.present { url in
            do {
              let meta = try container.scriptStore.importScript(from: url)
              logger.info("imported script \(meta.name, privacy: .public)")
              Task { await sourceManager.loadScript() }
              show(title: "导入成功", message: "已导入：\(meta.name)")
            } catch {
              logger.error("import failed: \(error.localizedDescription, privacy: .public)")
              show(title: "导入失败", message: error.localizedDescription)
            }
          }
        }
      } header: {
        Text("音源脚本")
      } footer: {
        Text("支持 LX Music 自定义音源脚本，用于解析歌曲播放地址与歌词。")
      }
      Section {
        TextField("服务器地址", text: $apiURL)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .keyboardType(.URL)
        TextField("请求 Key（可选）", text: $apiKey)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
        Button("保存并重载") {
          sourceManager.updateServerOverride(apiURL: apiURL, apiKey: apiKey)
          show(title: "已保存", message: "内置音源将使用新的服务器地址重新加载。")
        }
      } header: {
        Text("内置音源服务器")
      } footer: {
        Text("公共音源服务器可能随时失效。可填写自建的 LX Music API Server 地址；留空则使用脚本默认值。仅对内置换源生效。")
      }
      if let error = sourceManager.scriptError {
        Section("状态详情") {
          Text(error)
            .font(.footnote)
            .foregroundColor(LxTheme.red)
        }
      }
      Section("关于") {
        HStack {
          Text("应用")
          Spacer()
          Text("LX Music")
            .foregroundColor(.secondary)
        }
        HStack {
          Text("版本")
          Spacer()
          Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-")
            .foregroundColor(.secondary)
        }
      }
    }
    .navigationTitle("设置")
    .alert(alertTitle, isPresented: $showAlert) {
      Button("好", role: .cancel) {}
    } message: {
      Text(alertMessage)
    }
    .task {
      if apiURL.isEmpty { apiURL = sourceManager.apiURL }
      if apiKey.isEmpty { apiKey = sourceManager.apiKey }
      await sourceManager.loadScript()
    }
  }

  private func show(title: String, message: String) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
      alertTitle = title
      alertMessage = message
      showAlert = true
    }
  }
}

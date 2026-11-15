import OSLog
import SwiftUI

private let logger = Logger(subsystem: "com.hopedeng.lxmusic", category: "import")

struct SettingsView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var sourceManager: ScriptSourceManager

  @State private var alertTitle = ""
  @State private var alertMessage = ""
  @State private var showAlert = false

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

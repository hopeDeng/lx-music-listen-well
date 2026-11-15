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
      Section("音源脚本") {
        HStack {
          Text("当前")
          Spacer()
          Text(sourceManager.scriptName)
            .foregroundColor(.secondary)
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
      }
      if let error = sourceManager.scriptError {
        Section("状态") {
          Text(error)
            .foregroundColor(.red)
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

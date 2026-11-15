import SwiftUI

struct SettingsView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var library: LibraryViewModel

  @State private var showPicker = false
  @State private var importError: String?

  var body: some View {
    List {
      Section("音源脚本") {
        HStack {
          Text("当前")
          Spacer()
          Text(library.scriptName)
            .foregroundColor(.secondary)
        }
        Button("导入脚本…") {
          showPicker = true
        }
      }
      if let error = library.scriptError {
        Section("状态") {
          Text(error)
            .foregroundColor(.red)
        }
      }
    }
    .navigationTitle("设置")
    .sheet(isPresented: $showPicker) {
      DocumentPicker { url in
        do {
          try container.scriptStore.importScript(from: url)
          Task { await library.loadScript() }
        } catch {
          importError = error.localizedDescription
        }
      }
    }
    .alert("导入失败", isPresented: Binding(
      get: { importError != nil },
      set: { if !$0 { importError = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(importError ?? "")
    }
    .task {
      await library.loadScript()
    }
  }
}

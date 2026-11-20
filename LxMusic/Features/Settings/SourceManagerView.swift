import SwiftUI

struct SourceManagerView: View {
  @ObservedObject var store: ScriptStore
  @ObservedObject var manager: ScriptSourceManager
  @Environment(\.dismiss) private var dismiss

  @State private var alertTitle = ""
  @State private var alertMessage = ""
  @State private var showAlert = false

  private var firstEnabledID: String? {
    store.scripts.first(where: \.enabled)?.id
  }

  var body: some View {
    NavigationView {
      List {
        Section {
          if store.scripts.isEmpty {
            VStack(spacing: 8) {
              Text("还没有导入音源")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(LxTheme.text)
              Text("点击右上角 + 导入 LX Music 音源脚本（.js）")
                .font(.system(size: 12))
                .foregroundColor(LxTheme.dim)
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)
            .listRowBackground(Color.clear)
          } else {
            ForEach(store.scripts) { meta in
              row(meta)
                .listRowBackground(LxTheme.surface)
            }
            .onMove { source, destination in
              store.move(fromOffsets: source, toOffset: destination)
              reload()
            }
            .onDelete { offsets in
              store.remove(atOffsets: offsets)
              reload()
            }
          }
        } header: {
          Text("已导入")
        } footer: {
          Text("勾选启用音源；列表顺序即尝试顺序：首选音源失败时，会依次尝试后面勾选的音源。")
        }
      }
      .listStyle(.insetGrouped)
      .background(LxTheme.glow.ignoresSafeArea())
      .navigationTitle("音源")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .navigationBarLeading) {
          Button("完成") { dismiss() }
        }
        ToolbarItem(placement: .navigationBarTrailing) {
          EditButton()
        }
        ToolbarItem(placement: .navigationBarTrailing) {
          Button {
            importSource()
          } label: {
            Image(systemName: "plus")
          }
        }
      }
      .alert(alertTitle, isPresented: $showAlert) {
        Button("好", role: .cancel) {}
      } message: {
        Text(alertMessage)
      }
    }
    .navigationViewStyle(.stack)
  }

  private func row(_ meta: ScriptMeta) -> some View {
    Button {
      store.setEnabled(meta.id, enabled: !meta.enabled)
      reload()
    } label: {
      HStack(alignment: .center, spacing: 12) {
        Image(systemName: meta.enabled ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 21))
          .foregroundColor(meta.enabled ? LxTheme.cyan : LxTheme.faint)

        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 6) {
            Text(meta.name)
              .font(.system(size: 14, weight: .medium))
              .foregroundColor(meta.enabled ? LxTheme.text : LxTheme.dim)
              .lineLimit(1)
            if meta.id == firstEnabledID {
              tag("首选", color: LxTheme.cyan)
            }
            if manager.failedSourceNames.contains(meta.name) {
              tag("加载失败", color: LxTheme.pink)
            }
          }
          if !detail(meta).isEmpty {
            Text(detail(meta))
              .font(.system(size: 11))
              .foregroundColor(LxTheme.faint)
              .lineLimit(1)
          }
        }

        Spacer(minLength: 0)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func tag(_ text: String, color: Color) -> some View {
    Text(text)
      .font(.system(size: 9.5, weight: .semibold))
      .foregroundColor(color)
      .padding(.horizontal, 6)
      .padding(.vertical, 2)
      .background(color.opacity(0.12))
      .clipShape(Capsule())
  }

  private func detail(_ meta: ScriptMeta) -> String {
    var parts: [String] = []
    if !meta.version.isEmpty { parts.append("v\(meta.version)") }
    if !meta.author.isEmpty { parts.append(meta.author) }
    if !meta.description.isEmpty { parts.append(meta.description) }
    return parts.joined(separator: " · ")
  }

  private func importSource() {
    DocumentPickerPresenter.shared.present { url in
      do {
        let meta = try store.importScript(from: url)
        reload()
        show(title: "导入成功", message: "已导入「\(meta.name)」并勾选启用。")
      } catch {
        show(title: "导入失败", message: error.localizedDescription)
      }
    }
  }

  private func reload() {
    Task { await manager.loadScript() }
  }

  private func show(title: String, message: String) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
      alertTitle = title
      alertMessage = message
      showAlert = true
    }
  }
}

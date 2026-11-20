import SwiftUI

/// 音源管理（对照 Android Basic/UserApiEditModal/List.tsx + ImportBtn.tsx）：
/// 行 = name + v版本 + author + description + allowShowUpdateAlert 开关 + ×删除 confirm；
/// 点击行单选激活（写 common.apiSource）；导入 local/online 两入口；用户脚本上限 20。
struct SourceManagerView: View {
  @ObservedObject var store: ScriptStore
  @ObservedObject var manager: ScriptSourceManager
  @EnvironmentObject private var settings: LxSettings
  @Environment(\.dismiss) private var dismiss

  @State private var alertTitle = ""
  @State private var alertMessage = ""
  @State private var showAlert = false
  @State private var showOnlineInput = false
  @State private var onlineURL = ""
  @State private var pendingDelete: ScriptMeta?
  @State private var showDeleteConfirm = false

  /// 当前激活 id（""/bundled-default 归一为 "default"）。
  private var activeID: String {
    let raw = settings.string("common.apiSource")
    if raw.isEmpty || raw == "default" || raw == "bundled-default" { return "default" }
    return raw
  }

  private func rowID(_ meta: ScriptMeta) -> String {
    meta.id == "bundled-default" ? "default" : meta.id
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
              Text("点击右上角 + 本地或在线导入 LX Music 音源脚本（.js）")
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
                .listRowBackground(
                  rowID(meta) == activeID ? LxTheme.violet.opacity(0.14) : LxTheme.surface
                )
            }
          }
        } header: {
          Text("已导入")
        } footer: {
          Text("点击行选择当前音源（单选）；最多导入 \(ScriptStore.maxUserScripts) 个自定义音源。删除当前激活音源将回退内置默认音源。")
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
          Menu {
            Button {
              importLocal()
            } label: {
              Label("本地导入", systemImage: "doc")
            }
            Button {
              importOnline()
            } label: {
              Label("在线导入", systemImage: "link")
            }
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
      .alert("在线导入", isPresented: $showOnlineInput) {
        TextField("https://example.com/source.js", text: $onlineURL)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .keyboardType(.URL)
        Button("导入") { startOnlineImport() }
        Button("取消", role: .cancel) {}
      } message: {
        Text("输入音源脚本 URL（http/https，不超过 9MB）")
      }
      .alert("删除音源", isPresented: $showDeleteConfirm, presenting: pendingDelete) { meta in
        Button("删除", role: .destructive) {
          store.delete(id: meta.id)
          reload()
        }
        Button("取消", role: .cancel) {}
      } message: { meta in
        Text("确定删除「\(meta.name)」吗？若为当前激活音源，将回退内置默认音源。")
      }
    }
    .navigationViewStyle(.stack)
  }

  private func row(_ meta: ScriptMeta) -> some View {
    let isActive = rowID(meta) == activeID
    let isBundled = meta.id == "bundled-default"
    return HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Text(meta.name)
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(isActive ? LxTheme.text : LxTheme.dim)
            .lineLimit(1)
          if !meta.version.isEmpty {
            Text(Self.formatVersion(meta.version))
              .font(.system(size: 12))
              .foregroundColor(LxTheme.faint)
          }
          if !meta.author.isEmpty {
            Text(meta.author)
              .font(.system(size: 12))
              .foregroundColor(LxTheme.faint)
              .lineLimit(1)
          }
          if isActive {
            tag("使用中", color: LxTheme.violet)
          }
          if manager.failedSourceNames.contains(meta.name) {
            tag("加载失败", color: LxTheme.pink)
          }
        }
        if !meta.description.isEmpty {
          Text(meta.description)
            .font(.system(size: 12))
            .foregroundColor(LxTheme.faint)
            .lineLimit(2)
        }
        if !isBundled {
          Toggle(isOn: Binding(
            get: { meta.allowShowUpdateAlert },
            set: { store.setAllowShowUpdateAlert(meta.id, enabled: $0) }
          )) {
            Text("允许提示更新")
              .font(.system(size: 12))
              .foregroundColor(LxTheme.dim)
          }
          .toggleStyle(.switch)
          .tint(LxTheme.violet)
          .fixedSize()
        }
      }
      .contentShape(Rectangle())
      .onTapGesture { select(meta) }

      Spacer(minLength: 0)

      if !isBundled {
        Button {
          pendingDelete = meta
          showDeleteConfirm = true
        } label: {
          Image(systemName: "xmark")
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(LxTheme.faint)
            .padding(8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.vertical, 4)
  }

  /// 对照 Android List.tsx formatVersionName：/^\d/ 前加 v。
  static func formatVersion(_ version: String) -> String {
    version.range(of: #"^\d"#, options: .regularExpression) != nil ? "v\(version)" : version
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

  private func select(_ meta: ScriptMeta) {
    settings.set("common.apiSource", rowID(meta))
    reload()
  }

  private func guardLimit() -> Bool {
    if store.userScriptCount >= ScriptStore.maxUserScripts {
      show(title: "已达上限", message: "最多可导入 \(ScriptStore.maxUserScripts) 个自定义音源脚本，请先删除不需要的音源。")
      return false
    }
    return true
  }

  private func importLocal() {
    guard guardLimit() else { return }
    DocumentPickerPresenter.shared.present { url in
      do {
        let meta = try store.importScript(from: url)
        reload()
        show(title: "导入成功", message: "已导入「\(meta.name)」，点击行即可启用。")
      } catch {
        show(title: "导入失败", message: error.localizedDescription)
      }
    }
  }

  private func importOnline() {
    guard guardLimit() else { return }
    onlineURL = ""
    showOnlineInput = true
  }

  private func startOnlineImport() {
    let url = onlineURL.trimmingCharacters(in: .whitespacesAndNewlines)
    Task {
      do {
        let meta = try await store.importOnline(url: url)
        reload()
        show(title: "导入成功", message: "已导入「\(meta.name)」，点击行即可启用。")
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
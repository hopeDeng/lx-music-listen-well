import SwiftUI

/// 音源管理（对照 Android Basic/UserApiEditModal/List.tsx + ImportBtn.tsx）：
/// 行 = name + v版本 + author + description + 编辑态上移/下移/检查更新/删除；
/// 点击行单选激活（写 common.apiSource）；导入 local/online 两入口；用户脚本上限 20。
struct SourceManagerView: View {
  @ObservedObject var store: ScriptStore
  @ObservedObject var manager: ScriptSourceManager
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss
  @Environment(\.editMode) private var editMode
  @Environment(\.openURL) private var openURL

  @State private var alertTitle = ""
  @State private var alertMessage = ""
  @State private var showAlert = false
  @State private var showOnlineInput = false
  @State private var onlineURL = ""
  @State private var pendingDelete: ScriptMeta?
  @State private var showDeleteConfirm = false
  @State private var pendingUpdate: ScriptMeta?
  @State private var showUpdateAlert = false

  private var isEditing: Bool {
    editMode?.wrappedValue.isEditing == true
  }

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
    // S6 收尾修复：sheet 内 NavigationView+toolbar 在 iOS18 模拟器上
    // 点击失效（关闭/+ 均无响应）；改用与 PlayerQueueSheet 一致的
    // 纯 SwiftUI 头部（ZStack+VStack+HStack），List 与 alerts 保留。
    ZStack {
      LxTheme.glow.ignoresSafeArea()
      VStack(spacing: 0) {
        ZStack {
          Text(i18n.t("user_api_title"))
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(LxTheme.text)
          HStack {
            Button(i18n.t("close")) { dismiss() }
              .buttonStyle(.plain)
              .foregroundColor(.blue)
            Spacer()
            if store.userScriptCount > 0 {
              EditButton()
                .buttonStyle(.plain)
                .foregroundColor(.blue)
            }
            Menu {
              Button {
                importLocal()
              } label: {
                Label(i18n.t("user_api_btn_import_local"), systemImage: "doc")
              }
              Button {
                importOnline()
              } label: {
                Label(i18n.t("user_api_btn_import_online"), systemImage: "link")
              }
            } label: {
              Image(systemName: "plus")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.blue)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
            }
          }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)

        List {
        Section {
          if store.scripts.isEmpty {
            VStack(spacing: 8) {
              Text(i18n.t("user_api_empty"))
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(LxTheme.text)
              Text(i18n.t("user_api_empty_tip"))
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
          Text(i18n.t("user_api_list_imported"))
        } footer: {
          Text(i18n.t("user_api_list_footer", ["max": "\(ScriptStore.maxUserScripts)"]))
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
      }
        .listStyle(.insetGrouped)
      }
      .alert(alertTitle, isPresented: $showAlert) {
        Button(i18n.t("ok"), role: .cancel) {}
      } message: {
        Text(alertMessage)
      }
      .alert(i18n.t("user_api_btn_import_online"), isPresented: $showOnlineInput) {
        TextField("https://example.com/source.js", text: $onlineURL)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .keyboardType(.URL)
        Button(i18n.t("user_api_btn_import_online_input_confirm")) { startOnlineImport() }
        Button(i18n.t("cancel"), role: .cancel) {}
      } message: {
        Text(i18n.t("user_api_btn_import_online_input_tip") + " (http/https, ≤9MB)")
      }
      .alert(i18n.t("user_api_remove_title"), isPresented: $showDeleteConfirm, presenting: pendingDelete) { meta in
        Button(i18n.t("confirm_button_text"), role: .destructive) {
          store.delete(id: meta.id)
          reload()
        }
        Button(i18n.t("cancel_button_text_2"), role: .cancel) {}
      } message: { meta in
        Text(i18n.t("user_api_remove_tip", ["name": meta.name]))
      }
      .alert(i18n.t("user_api_update_alert", ["name": pendingUpdate?.name ?? ""]), isPresented: $showUpdateAlert, presenting: pendingUpdate) { meta in
        Button(i18n.t("user_api_update_alert_open_url")) {
          guard let url = URL(string: meta.homepage) else { return }
          openURL(url)
        }
        Button(i18n.t("cancel"), role: .cancel) {}
      }
    }
  }

  private func row(_ meta: ScriptMeta) -> some View {
    let isActive = rowID(meta) == activeID
    let isBundled = meta.id == ScriptSourceManager.bundledScriptID
    return HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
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
              tag(i18n.t("user_api_in_use"), color: LxTheme.violet)
            }
            if manager.failedSourceNames.contains(meta.name) {
              tag(i18n.t("setting_basic_source_status_failed"), color: LxTheme.pink)
            }
          }
          if !meta.description.isEmpty {
            Text(meta.description)
              .font(.system(size: 12))
              .foregroundColor(LxTheme.faint)
              .lineLimit(2)
          }
        }

      }
      .contentShape(Rectangle())
      .onTapGesture { select(meta) }

      Spacer(minLength: 0)

      if isEditing && !isBundled {
        HStack(spacing: 4) {
          if store.userScriptCount > 1 {
            Button {
              reorderRow(meta, upward: true)
            } label: {
              Image(systemName: "chevron.up")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(LxTheme.faint)
                .padding(6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canReorderRow(meta, upward: true))
            Button {
              reorderRow(meta, upward: false)
            } label: {
              Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(LxTheme.faint)
                .padding(6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canReorderRow(meta, upward: false))
          }
          if URL(string: meta.homepage) != nil {
            Button {
              checkUpdate(meta)
            } label: {
              Text(i18n.t("user_api_check_update"))
                .font(.system(size: 11))
                .foregroundColor(LxTheme.faint)
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
          }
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
    }
    .padding(.vertical, 4)
    .contentShape(Rectangle())
  }

  private func canReorderRow(_ meta: ScriptMeta, upward: Bool) -> Bool {
    guard let source = store.scripts.firstIndex(where: { $0.id == meta.id }) else { return false }
    let destination = upward ? source - 1 : source + 2
    return SourceReorder.canMove(from: IndexSet(integer: source), to: destination, in: store.scripts)
  }

  private func reorderRow(_ meta: ScriptMeta, upward: Bool) {
    guard let source = store.scripts.firstIndex(where: { $0.id == meta.id }),
          canReorderRow(meta, upward: upward) else { return }
    let destination = upward ? source - 1 : source + 2
    store.move(fromOffsets: IndexSet(integer: source), toOffset: destination)
    reload()
  }

  private func checkUpdate(_ meta: ScriptMeta) {
    guard let url = URL(string: meta.homepage),
          ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
    pendingUpdate = meta
    showUpdateAlert = true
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
      show(title: i18n.t("user_api_btn_import"), message: i18n.t("user_api_max_tip"))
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
        show(title: i18n.t("user_api_import_success_tip"), message: meta.name)
      } catch {
        show(title: i18n.t("user_api_btn_import"), message: i18n.t("user_api_import_failed_tip", ["message": error.localizedDescription]))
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
        show(title: i18n.t("user_api_import_success_tip"), message: meta.name)
      } catch {
        show(title: i18n.t("user_api_btn_import"), message: i18n.t("user_api_import_failed_tip", ["message": error.localizedDescription]))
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

private extension View {
  @ViewBuilder
  func `if`(_ condition: Bool, transform: (Self) -> some View) -> some View {
    if condition {
      transform(self)
    } else {
      self
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return SourceManagerView(store: container.scriptStore, manager: container.sourceManager)
    .previewEnvironment(container)
}
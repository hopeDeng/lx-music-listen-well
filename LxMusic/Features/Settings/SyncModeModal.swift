import SwiftUI

/// 对照 Android navigation/components/SyncModeModal.tsx：
/// list/dislike 两模块的 merge/overwrite 双向 + 完全覆盖 + 取消同步。

struct SyncModeRequest: Identifiable, Equatable {
  let id = UUID()
  let serverName: String
  let module: String
}

/// SyncClient.selectSyncMode 闭包的 UI 桥：挂起 RPC 直到用户在弹窗中选择。
@MainActor
final class SyncModeSelection: ObservableObject {
  @Published var request: SyncModeRequest?
  private var continuation: CheckedContinuation<String, Never>?

  func select(serverName: String, module: String) async -> String {
    cancel()
    return await withCheckedContinuation { continuation in
      self.continuation = continuation
      request = SyncModeRequest(serverName: serverName, module: module)
    }
  }

  func choose(_ mode: String) {
    request = nil
    continuation?.resume(returning: mode)
    continuation = nil
  }

  func cancel() {
    choose("cancel")
  }
}

struct SyncModeModal: View {
  let request: SyncModeRequest
  let onSelect: (String) -> Void

  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager
  @State private var fullOverwrite = false

  private var isList: Bool { request.module == "list" }

  private var title: String {
    i18n.t(isList ? "sync__list_mode_title" : "sync__dislike_mode_title", ["name": request.serverName])
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          mergeGroup
          overwriteGroup
          otherGroup
          tips
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .lxPresentationDetents([.large] as Set<LxDetent>)
  }

  // iOS18 模拟器 sheet 内禁用 NavigationView/.toolbar，纯 HStack header
  private var header: some View {
    HStack(spacing: 0) {
      Button {
        onSelect("cancel")
      } label: {
        Image(systemName: "chevron.left")
          .font(.system(size: 18, weight: .semibold))
          .foregroundColor(themeManager.color("c-font"))
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)

      Text(title)
        .font(.system(size: 16))
        .foregroundColor(themeManager.color("c-font"))
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)

      Color.clear.frame(width: 44, height: 44)
    }
  }

  private var mergeGroup: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(i18n.t("sync__mode_merge_tip"))
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
      HStack(spacing: 15) {
        modeButton(i18n.t("sync__mode_merge_btn_local_remote"), mode: "merge_local_remote")
        modeButton(i18n.t("sync__mode_merge_btn_remote_local"), mode: "merge_remote_local")
      }
    }
  }

  private var overwriteGroup: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(i18n.t("sync__mode_overwrite_label"))
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
      HStack(spacing: 15) {
        modeButton(i18n.t("sync__mode_overwrite_btn_local_remote"), mode: "overwrite_local_remote")
        modeButton(i18n.t("sync__mode_overwrite_btn_remote_local"), mode: "overwrite_remote_local")
      }
      if isList {
        Toggle(isOn: $fullOverwrite) {
          Text(i18n.t("sync__mode_overwrite"))
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font"))
        }
        .tint(themeManager.color("c-primary"))
      }
    }
  }

  private var otherGroup: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(i18n.t("sync__mode_other_label"))
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
      HStack {
        modeButton(i18n.t("sync__mode_overwrite_btn_cancel"), mode: "cancel")
        Spacer(minLength: 0)
      }
    }
  }

  private var tips: some View {
    let prefix = isList ? "sync__list_mode" : "sync__dislike_mode"
    return VStack(alignment: .leading, spacing: 5) {
      tip(i18n.t("sync__mode_merge_tip"), desc: i18n.t("\(prefix)_merge_tip_desc"))
      tip(i18n.t("sync__mode_overwrite_tip"), desc: i18n.t("\(prefix)_overwrite_tip_desc"))
      tip(i18n.t("sync__mode_other_tip"), desc: i18n.t("\(prefix)_other_tip_desc"))
    }
    .padding(.top, 6)
  }

  private func tip(_ title: String, desc: String) -> some View {
    (Text(title).fontWeight(.bold) + Text(desc))
      .font(.system(size: 12))
      .foregroundColor(themeManager.color("c-font-label"))
      .fixedSize(horizontal: false, vertical: true)
  }

  private func modeButton(_ label: String, mode: String) -> some View {
    Button {
      var mode = mode
      if isList, fullOverwrite, mode.hasPrefix("overwrite") { mode += "_full" }
      onSelect(mode)
    } label: {
      Text(label)
        .font(.system(size: 13))
        .foregroundColor(themeManager.color("c-button-font"))
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 9)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 36)
        .background(themeManager.color("c-button-background"))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return SyncModeModal(
    request: SyncModeRequest(serverName: "预览同步服务", module: "list"),
    onSelect: { _ in }
  )
    .previewEnvironment(container)
}
import SwiftUI

/// 对照 Android navigation/components/VersionModal.tsx：checking/idle/error + isLatest/new/unknown。
/// iOS 无 APK 安装通道：更新按钮降级为打开 GitHub Releases 页（Backlog）。
struct VersionModal: View {
  @ObservedObject var model: VersionCheckModel
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager
  @Environment(\.openURL) private var openURL

  private var title: String {
    if model.status == .checking { return i18n.t("version_title_checking") }
    if model.isLatest { return i18n.t("version_title_latest") }
    if model.isUnknown { return i18n.t("version_title_unknown") }
    return i18n.t("version_title_new")
  }

  private var showIgnore: Bool {
    model.status == .idle && !model.isLatest && !model.isUnknown && model.newVersion != nil
  }

  private var ignoreTitle: String {
    model.ignoredVersion == model.newVersion?.version ? "version_btn_ignore_cancel" : "version_btn_ignore"
  }

  private var history: [VersionChecker.History] {
    (model.newVersion?.history ?? []).filter {
      VersionChecker.compareVer(model.currentVersion, $0.version) < 0
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          if let info = model.newVersion {
            label(i18n.t("version_label_latest_ver") + info.version)
            label(i18n.t("version_label_current_ver") + model.currentVersion)
            if !info.desc.isEmpty {
              label(i18n.t("version_label_change_log"))
              desc(info.desc)
            }
            if !history.isEmpty {
              label(i18n.t("version_label_history"))
              ForEach(Array(history.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 3) {
                  label("v" + item.version)
                  desc(item.desc)
                }
              }
            }
          } else {
            label(i18n.t("version_label_current_ver") + model.currentVersion)
          }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      if model.isUnknown {
        Text(i18n.t("version_tip_unknown"))
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-primary"))
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 15)
          .padding(.bottom, 8)
      }
      buttons
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .lxPresentationDetents([.medium, .large] as Set<LxDetent>)
  }

  // iOS18 模拟器 sheet 内禁用 NavigationView/.toolbar，纯 HStack header
  private var header: some View {
    HStack(spacing: 0) {
      Button {
        model.showSheet = false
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

  private var buttons: some View {
    HStack(spacing: 15) {
      if showIgnore {
        button(i18n.t(ignoreTitle)) { model.toggleIgnore() }
      }
      button(i18n.t("version_btn_close")) { model.showSheet = false }
      if model.isUnknown {
        button(i18n.t("version_btn_failed")) { Task { await model.checkUpdate() } }
      } else if model.status == .idle, !model.isLatest, model.newVersion != nil {
        button(i18n.t("version_btn_new")) {
          if let url = URL(string: "https://github.com/lyswhut/lx-music-mobile/releases") {
            openURL(url)
          }
        }
      }
    }
    .padding(.horizontal, 15)
    .padding(.bottom, 15)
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

  private func label(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 14))
      .foregroundColor(themeManager.color("c-font"))
      .fixedSize(horizontal: false, vertical: true)
  }

  private func desc(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 13))
      .foregroundColor(themeManager.color("c-font"))
      .fixedSize(horizontal: false, vertical: true)
      .textSelection(.enabled)
      .padding(.leading, 10)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return VersionModal(model: container.versionModel)
    .previewEnvironment(container)
}
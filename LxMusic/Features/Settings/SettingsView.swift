import SwiftUI

/// 设置页壳，重建对照 Android `screens/Home/Views/Setting/`：
/// 顶部横向 ScrollView Tab 导航（Vertical/NavList.tsx，高 50，10 分组，
/// 选中 c-primary 背景白字圆角）+ 下方单页 ScrollView 渲染全部组
/// （Vertical/Main.tsx），Tab 点击 scrollTo 组锚点 + 高亮。
/// 10 组全部装配（S6-T3 Basic/Player + S6-T4 其余八组）。
struct SettingsView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var sourceManager: ScriptSourceManager

  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  @State private var activeGroup: LxSettingGroup = .basic
  /// S6 收尾修复：音源管理 sheet 挂外层容器，避免 ScrollView 内容中
  /// present 导致 sheet 内点击失效。
  @State private var showSourceManager = false

  /// 分组序对照 Horizontal/Main.tsx:14-25（无独立 lyric 组，
  /// 翻译/罗马音开关在 player）。
  enum LxSettingGroup: String, CaseIterable, Identifiable {
    case basic
    case player
    case lyricDesktop = "lyric_desktop"
    case search
    case list
    case sync
    case backup
    case other
    case version
    case about

    var id: String { rawValue }
    var titleKey: String { "setting_\(rawValue)" }
  }

  var body: some View {
    // S6-T6 修复：横向 Tab 的 ScrollView 与内容 ScrollView 同处一个
    // ScrollViewReader 时 iOS 18 scrollTo 静默失效；reader 仅包内容
    // ScrollView，Tab 点击改 activeGroup 经 onChange 触发跳转。
    VStack(spacing: 0) {
      navBar()
      ScrollViewReader { proxy in
        ScrollView(showsIndicators: false) {
          VStack(alignment: .leading, spacing: 28) {
            ForEach(LxSettingGroup.allCases) { group in
              section(for: group)
                .id(group.id)
            }
          }
          .padding(.horizontal, 15)
          .padding(.top, 15)
          .padding(.bottom, 28)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: activeGroup) { group in
          withAnimation(.easeInOut(duration: 0.25)) {
            proxy.scrollTo(group.id, anchor: .top)
          }
        }
        // Android InputItem 点击外部即 onBlur 回写；iOS 以滚动收起键盘
        // 触发失焦提交（S6-T6），避免非法输入滞留输入框。
        .lxScrollDismissesKeyboard()
      }
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .sheet(isPresented: $showSourceManager) {
      SourceManagerView(store: container.scriptStore, manager: sourceManager)
    }
  }

  // MARK: - 横向 Tab 导航（NavList.tsx）

  private func navBar() -> some View {
    VStack(spacing: 0) {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 5) {
          ForEach(LxSettingGroup.allCases) { group in
            tabItem(group)
          }
        }
        .padding(5)
      }
      .frame(height: 50)
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  private func tabItem(_ group: LxSettingGroup) -> some View {
    let isActive = group == activeGroup
    return Button {
      activeGroup = group
    } label: {
      Text(i18n.t(group.titleKey))
        .font(.system(size: 14))
        .lineLimit(1)
        .foregroundColor(isActive ? .white : themeManager.color("c-font"))
        .padding(.horizontal, 15)
        .frame(height: 40)
        .background(isActive ? themeManager.color("c-primary") : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  // MARK: - 单页全组渲染（Main.tsx）

  @ViewBuilder
  private func section(for group: LxSettingGroup) -> some View {
    switch group {
    case .basic:
      BasicSettingsGroup(container: container, sourceManager: sourceManager, showSourceManager: $showSourceManager)
    case .player:
      PlayerSettingsGroup()
    case .lyricDesktop:
      LyricDesktopSettingsGroup()
    case .search:
      SearchSettingsGroup()
    case .list:
      ListSettingsGroup()
    case .sync:
      SyncSettingsGroup(syncClient: container.syncClient, modeSelection: container.syncModeSelection)
    case .backup:
      BackupSettingsGroup()
    case .other:
      OtherSettingsGroup(container: container)
    case .version:
      VersionSettingsGroup()
    case .about:
      AboutSettingsGroup()
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return SettingsView(container: container, sourceManager: container.sourceManager)
    .previewEnvironment(container)
}
import SwiftUI

/// 导航 Tab 定义，复刻 Android `src/config/constant.ts` NAV_MENUS：
/// 搜索 / 歌单 / 排行榜 / 我的列表 / 设置。
enum LxNavTab: Int, CaseIterable, Identifiable {
  case search
  case songlist
  case top
  case love
  case setting

  var id: Int { rawValue }

  /// UserDefaults 持久化键：记住上次所在 Tab。
  static let lastTabKey = "nav.lastTab"

  var titleKey: String {
    switch self {
    case .search: return "nav_search"
    case .songlist: return "nav_songlist"
    case .top: return "nav_top"
    case .love: return "nav_love"
    case .setting: return "nav_setting"
    }
  }

  var icon: String {
    switch self {
    case .search: return "magnifyingglass"
    case .songlist: return "square.stack"
    case .top: return "chart.bar"
    case .love: return "heart"
    case .setting: return "gearshape"
    }
  }
}

/// 抽屉菜单：列出 5 个导航项（图标 + 本地化标题），点击切 Tab。
struct DrawerMenu: View {
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var settings: LxSettings

  let selected: LxNavTab
  let onSelect: (LxNavTab) -> Void
  let onSettings: () -> Void
  let onExit: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      BrandMark()
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
        .padding(.bottom, 50)
        .background(themeManager.color("c-primary-light-700-alpha-500"))

      ForEach(LxNavTab.allCases) { tab in
        Button {
          onSelect(tab)
        } label: {
          HStack(spacing: 14) {
            Image(systemName: tab.icon)
              .font(.system(size: 16, weight: .medium))
              .frame(width: 22)
            Text(i18n.t(tab.titleKey))
              .font(.system(size: 15, weight: selected == tab ? .semibold : .regular))
            Spacer()
          }
          .foregroundColor(
            selected == tab
              ? themeManager.color("c-primary")
              : themeManager.color("c-font")
          )
          .padding(.horizontal, 18)
          .padding(.vertical, 13)
          .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
              .fill(
                selected == tab
                  ? themeManager.color("c-primary").opacity(0.12)
                  : Color.clear
              )
          )
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
      }

      Spacer(minLength: 0)

      drawerAction(icon: "music.note.list", title: i18n.t("drawer_music_manage")) {
        onSelect(.love)
      }
      drawerAction(icon: "gearshape", title: i18n.t("nav_setting")) {
        onSettings()
      }
      if settings.bool("common.showExitBtn") {
        drawerAction(
          icon: "rectangle.portrait.and.arrow.right",
          title: i18n.t("common.exit_app")
        ) {
          onExit()
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(themeManager.color("c-content-background").ignoresSafeArea())
  }

  private func drawerAction(icon: String, title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 14) {
        Image(systemName: icon)
          .font(.system(size: 16, weight: .medium))
          .frame(width: 22)
        Text(title)
          .font(.system(size: 15))
        Spacer(minLength: 0)
      }
      .foregroundColor(themeManager.color("c-font"))
      .padding(.horizontal, 18)
      .padding(.vertical, 13)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return DrawerMenu(
    selected: .search,
    onSelect: { _ in },
    onSettings: {},
    onExit: {}
  )
  .frame(width: 300, height: 700)
  .previewEnvironment(container)
}
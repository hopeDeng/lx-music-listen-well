import SwiftUI

private enum DrawerEntry: Hashable {
  case tab(LxNavTab)
  case about

  static let allCases: [DrawerEntry] = LxNavTab.allCases.map(DrawerEntry.tab) + [.about]

  var titleKey: String {
    switch self {
    case .tab(let tab): return tab.titleKey
    case .about: return "nav_about"
    }
  }

  var icon: String {
    switch self {
    case .tab(let tab): return tab.icon
    case .about: return "info.circle"
    }
  }
}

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

/// 抽屉菜单：列出 5 个导航项与关于入口（图标 + 本地化标题），点击切页或打开关于。
struct DrawerMenu: View {
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  let selected: LxNavTab
  let onSelect: (LxNavTab) -> Void
  let onAbout: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      BrandMark()
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
        .padding(.bottom, 50)
        .background(themeManager.color("c-primary-light-700-alpha-500"))

      ForEach(DrawerEntry.allCases, id: \.self) { entry in
        Button {
          switch entry {
          case .tab(let tab):
            onSelect(tab)
          case .about:
            onAbout()
          }
        } label: {
          HStack(spacing: 14) {
            Image(systemName: entry.icon)
              .font(.system(size: 16, weight: .medium))
              .frame(width: 22)
            Text(i18n.t(entry.titleKey))
              .font(.system(size: 15, weight: isSelected(entry) ? .semibold : .regular))
            Spacer()
          }
          .foregroundColor(
            isSelected(entry)
              ? themeManager.color("c-primary")
              : themeManager.color("c-font")
          )
          .padding(.horizontal, 18)
          .padding(.vertical, 13)
          .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
              .fill(
                isSelected(entry)
                  ? themeManager.color("c-primary").opacity(0.12)
                  : Color.clear
              )
          )
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(themeManager.color("c-content-background").ignoresSafeArea())
  }

  private func isSelected(_ entry: DrawerEntry) -> Bool {
    guard case .tab(let tab) = entry else { return false }
    return tab == selected
  }
}

#Preview {
  let container = PreviewContainer.make()
  return DrawerMenu(
    selected: .search,
    onSelect: { _ in },
    onAbout: {}
  )
  .frame(width: 300, height: 700)
  .previewEnvironment(container)
}

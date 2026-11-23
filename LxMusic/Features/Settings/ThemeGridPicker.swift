import SwiftUI

/// 主题网格选择器，对照 Android `settings/Theme/Theme.tsx`：
/// 16 主题色块 29x29 圆角 4，外框 36x36 描边 1.6（选中描边 c-theme），
/// 名称 12 号（theme_<id> i18n）。默认仅显示当前选中块 + 「更多主题」
/// 按钮，点击展开全网格（FlowLayout wrap）。点击色块 themeManager.apply
/// 即时全局生效。
struct ThemeGridPicker: View {
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n

  @State private var showAll = false

  private var activeId: String { settings.string("theme.id") }

  var body: some View {
    LxSubTitle(title: i18n.t("setting_basic_theme")) {
      SearchFlowLayout(spacing: 10, lineSpacing: 10) {
        ForEach(LxThemeCatalog.all, id: \.id) { raw in
          if showAll || raw.id == activeId {
            item(raw)
          }
        }
        if !showAll {
          moreButton
        }
      }
    }
  }

  private func item(_ raw: LxRawTheme) -> some View {
    let isActive = raw.id == activeId
    let preview = Self.previewColor(raw)
    return Button {
      themeManager.apply(id: raw.id)
    } label: {
      VStack(spacing: 2) {
        ZStack {
          RoundedRectangle(cornerRadius: 4, style: .continuous)
            .stroke(isActive ? preview : Color.clear, lineWidth: 1.6)
            .frame(width: 36, height: 36)
          RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(preview)
            .frame(width: 29, height: 29)
        }
        Text(i18n.t("theme_\(raw.id)"))
          .font(.system(size: 12))
          .foregroundColor(isActive ? preview : themeManager.color("c-font"))
          .lineLimit(1)
      }
      .frame(width: 62)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private var moreButton: some View {
    Button {
      showAll = true
    } label: {
      HStack(spacing: 8) {
        Text(i18n.t("setting_basic_theme_more_btn_show"))
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-primary"))
          .lineLimit(1)
        Image(systemName: "chevron.right")
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-primary"))
      }
      .frame(height: 62)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  /// 预览色取 raw 主题 c-theme（缺失回退 c-primary）。
  static func previewColor(_ raw: LxRawTheme) -> Color {
    let active = LxActiveTheme(raw: raw)
    return active.color("c-theme") ?? active.color("c-primary") ?? .gray
  }
}

#Preview {
  let container = PreviewContainer.make()
  container.settings.set("theme.id", "green")
  return ThemeGridPicker()
    .previewEnvironment(container)
}
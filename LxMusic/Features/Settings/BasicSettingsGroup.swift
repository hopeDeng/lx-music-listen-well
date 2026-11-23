import SwiftUI

/// 基本设置组，对照 Android `settings/Basic/index.tsx`：
/// 9 开关 + 主题网格 + 抽屉弹出方向 + 语言 + 字体大小 + 分享方式 +
/// 自定义源单选 + 歌曲来源名称。全部即时写 LxSettings。
struct BasicSettingsGroup: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var sourceManager: ScriptSourceManager
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  @Binding var showSourceManager: Bool

  var body: some View {
    LxSection(title: i18n.t("setting_basic")) {
      LxCheckRow(title: i18n.t("setting_basic_startup_auto_play"), key: "player.startupAutoPlay")
      LxCheckRow(title: i18n.t("setting_basic_startup_push_play_detail_screen"), key: "player.startupPushPlayDetailScreen")
      LxCheckRow(title: i18n.t("setting_basic_show_back_btn"), key: "common.showBackBtn")
      LxCheckRow(title: i18n.t("setting_basic_show_exit_btn"), key: "common.showExitBtn")
      LxCheckRow(title: i18n.t("setting_basic_auto_hide_play_bar"), key: "common.autoHidePlayBar")
      LxCheckRow(title: i18n.t("setting_home_pagination"), key: "common.homePagination")
      LxCheckRow(title: i18n.t("setting_basic_allow_progress_bar_seek"), key: "common.allowProgressBarSeek")
      LxCheckRow(title: i18n.t("setting_basic_use_system_file_selector"), key: "common.useSystemFileSelector")
      LxCheckRow(
        title: i18n.t("setting_basic_always_keep_statusbar_height"),
        key: "common.alwaysKeepStatusbarHeight",
        tip: i18n.t("setting_basic_always_keep_statusbar_height_tip")
      )

      LxCheckRow(title: i18n.t("setting_basic_theme_auto_theme"), key: "common.isAutoTheme")
      LxCheckRow(title: i18n.t("setting_basic_theme_dynamic_bg"), key: "theme.dynamicBg")
      LxCheckRow(title: i18n.t("setting_basic_theme_font_shadow"), key: "theme.fontShadow")
      LxCheckRow(title: i18n.t("setting_basic_theme_hide_bg_dark"), key: "theme.hideBgDark")
      ThemeGridPicker()
      drawerLayoutPosition
      language
      fontSize
      shareType
      apiSource
      sourceNameType
    }
  }

  // MARK: - 抽屉弹出方向（DrawerLayoutPosition.tsx）

  private var drawerLayoutPosition: some View {
    LxSubTitle(title: i18n.t("setting_basic_drawer_layout_position")) {
      LxRadioGroup(
        options: [
          LxRadioOption(id: "left", label: i18n.t("setting_basic_drawer_layout_position_left")),
          LxRadioOption(id: "right", label: i18n.t("setting_basic_drawer_layout_position_right")),
        ],
        selected: settings.string("common.drawerLayoutPosition")
      ) { id in
        settings.set("common.drawerLayoutPosition", id)
      }
    }
  }

  // MARK: - 语言（Language.tsx，setLang 即时生效）

  private var language: some View {
    let current = settings.string("common.langId")
    return LxSubTitle(title: i18n.t("setting_basic_lang")) {
      LxRadioGroup(
        options: [
          LxRadioOption(id: "zh-cn", label: "简体中文"),
          LxRadioOption(id: "zh-tw", label: "繁體中文"),
          LxRadioOption(id: "en-us", label: "English"),
        ],
        selected: current.isEmpty ? "zh-cn" : current
      ) { id in
        settings.set("common.langId", id)
        i18n.setLang(id)
      }
    }
  }

  // MARK: - 字体大小（FontSize.tsx 六档 + 实时预览）

  /// Backlog(S6)：Android setFontSize 将乘数应用到全局 UI 字号；
  /// iOS 暂仅存键 + 预览，全局应用待后续迭代。
  private static let fontSizeKey = "common.fontSize"
  private static let fontSizeList: [(size: Double, nameKey: String)] = [
    (0.8, "setting_basic_font_size_80"),
    (0.9, "setting_basic_font_size_90"),
    (1.0, "setting_basic_font_size_100"),
    (1.1, "setting_basic_font_size_110"),
    (1.2, "setting_basic_font_size_120"),
    (1.3, "setting_basic_font_size_130"),
  ]

  private var fontSizeValue: Double {
    (settings.value(Self.fontSizeKey) as? Double) ?? 1.0
  }

  private var fontSize: some View {
    LxSubTitle(title: i18n.t("setting_basic_font_size")) {
      Text(i18n.t("setting_basic_font_size_preview"))
        .font(.system(size: 14 * fontSizeValue))
        .foregroundColor(themeManager.color("c-primary"))
        .frame(maxWidth: .infinity, minHeight: 45, alignment: .leading)
      LxRadioGroup(
        options: Self.fontSizeList.map {
          LxRadioOption(id: String(format: "%.1f", $0.size), label: i18n.t($0.nameKey))
        },
        selected: String(format: "%.1f", fontSizeValue)
      ) { id in
        if let size = Double(id) {
          settings.set(Self.fontSizeKey, size)
        }
      }
    }
  }

  // MARK: - 分享方式（ShareType.tsx）

  private var shareType: some View {
    LxSubTitle(title: i18n.t("setting_basic_share_type")) {
      LxRadioGroup(
        options: [
          LxRadioOption(id: "system", label: i18n.t("setting_basic_share_type_system")),
          LxRadioOption(id: "clipboard", label: i18n.t("setting_basic_share_type_clipboard")),
        ],
        selected: settings.string("common.shareType")
      ) { id in
        settings.set("common.shareType", id)
      }
    }
  }

  // MARK: - 自定义源（Source.tsx：内置「默认音源」+ 用户脚本单选）

  private var apiSource: some View {
    let current = settings.string("common.apiSource")
    var options = [LxRadioOption(id: "default", label: i18n.t("setting_basic_source_default"))]
    // 内置 bundled-default 由「默认音源」代表，不重复列出。
    options += container.scriptStore.scripts
      .filter { $0.id != "bundled-default" }
      .map { LxRadioOption(id: $0.id, label: $0.name) }
    return LxSubTitle(title: i18n.t("setting_basic_source")) {
      // S6-T5：写键 + 即时重载激活（ScriptSourceManager 单选）。
      LxRadioGroup(
        options: options,
        selected: current.isEmpty ? "default" : current,
        vertical: true
      ) { id in
        settings.set("common.apiSource", id)
        Task { await sourceManager.loadScript() }
      }
      Button {
        showSourceManager = true
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "list.bullet")
          Text(i18n.t("setting_basic_source_user_api_btn"))
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundColor(themeManager.color("c-primary"))
        .padding(.vertical, 8)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
  }

  // MARK: - 歌曲来源名称（SourceName.tsx）

  private var sourceNameType: some View {
    LxSubTitle(title: i18n.t("setting_basic_sourcename")) {
      LxRadioGroup(
        options: [
          LxRadioOption(id: "real", label: i18n.t("setting_basic_sourcename_real")),
          LxRadioOption(id: "alias", label: i18n.t("setting_basic_sourcename_alias")),
        ],
        selected: settings.string("common.sourceNameType")
      ) { id in
        settings.set("common.sourceNameType", id)
      }
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  @State var showSourceManager = false
  return BasicSettingsGroup(
    container: container,
    sourceManager: container.sourceManager,
    showSourceManager: $showSourceManager
  )
    .previewEnvironment(container)
}
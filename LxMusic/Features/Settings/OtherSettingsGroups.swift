import SwiftUI
import UIKit

/// 设置页其余八分组中的六组（List/Search/LyricDesktop/Backup/Other/Version）
/// + Sync/About 装配组，对照 Android `settings/` 同名目录（S6-T4）。
/// Sync 接 lx-sync 客户端（S7-T6）；About 四链接对照 About.tsx:24-40。

// MARK: - 列表设置（settings/List/index.tsx）

struct ListSettingsGroup: View {
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var i18n: LxI18n

  var body: some View {
    LxSection(title: i18n.t("setting_list")) {
      LxCheckRow(title: i18n.t("setting_list_click_action"), key: "list.isClickPlayList")
      LxCheckRow(title: i18n.t("setting_list_show_album_name"), key: "list.isShowAlbumName")
      // Android 键名即带空格（zh-cn.json "setting_list_show interval"）
      LxCheckRow(title: i18n.t("setting_list_show interval"), key: "list.isShowInterval")
      addMusicLocationType
    }
  }

  /// AddMusicLocationType.tsx：top/bottom 内联单选。
  private var addMusicLocationType: some View {
    LxSubTitle(title: i18n.t("setting_list_add_music_location_type")) {
      LxRadioGroup(
        options: [
          LxRadioOption(id: "top", label: i18n.t("setting_list_add_music_location_type_top")),
          LxRadioOption(id: "bottom", label: i18n.t("setting_list_add_music_location_type_bottom")),
        ],
        selected: settings.string("list.addMusicLocationType")
      ) { id in
        settings.set("list.addMusicLocationType", id)
      }
    }
  }
}

// MARK: - 搜索设置（settings/Search/index.tsx）

struct SearchSettingsGroup: View {
  @EnvironmentObject private var i18n: LxI18n

  var body: some View {
    LxSection(title: i18n.t("setting_search")) {
      LxCheckRow(title: i18n.t("setting_search_show_hot_search"), key: "search.isShowHotSearch")
      LxCheckRow(title: i18n.t("setting_search_show_history_search"), key: "search.isShowHistorySearch")
    }
  }
}

// MARK: - 桌面歌词（settings/LyricDesktop/index.tsx）

/// iOS 无桌面歌词机制：整组控件置灰（.disabled 传播），仍显示键当前值。
/// Backlog(S6)：桌面歌词整组功能。键名以 defaultSetting.ts 为准
/// （isLock/width/style.fontSize/style.opacity，非计划草稿中的别名）。
struct LyricDesktopSettingsGroup: View {
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  /// Theme.tsx 九色预设（playedColor, shadowColor）。
  private static let themePresets: [UInt] = [
    0x08E664, 0xFFFA12, 0x019CE4, 0xFF1222, 0xEF6976,
    0xC851D4, 0xFFA600, 0x000000, 0xFFFFFF,
  ]

  var body: some View {
    LxSection(title: i18n.t("setting_lyric_desktop")) {
      VStack(alignment: .leading, spacing: 10) {
        Text("iOS 暂不支持桌面歌词，以下设置仅展示。")
          .font(.system(size: 12))
          .foregroundColor(themeManager.color("c-font-label"))
          .padding(.leading, 25)

        LxCheckRow(title: i18n.t("setting_lyric_desktop_enable"), key: "desktopLyric.enable")
        LxCheckRow(title: i18n.t("setting_lyric_desktop_lock"), key: "desktopLyric.isLock")
        LxCheckRow(title: i18n.t("setting_lyric_desktop_toggle_anima"), key: "desktopLyric.showToggleAnima")
        LxCheckRow(title: i18n.t("setting_lyric_desktop_single_line"), key: "desktopLyric.isSingleLine")

        themeColors
        slider(title: i18n.t("setting_lyric_desktop_text_size"), key: "desktopLyric.style.fontSize", range: 100...500, step: 2)
        slider(title: i18n.t("setting_lyric_desktop_view_width"), key: "desktopLyric.width", range: 10...100, step: 1)
        slider(title: i18n.t("setting_lyric_desktop_maxlineNum"), key: "desktopLyric.maxLineNum", range: 1...8, step: 1)
        slider(title: i18n.t("setting_lyric_desktop_text_opacity"), key: "desktopLyric.style.opacity", range: 10...100, step: 2)
        textPosition(
          title: i18n.t("setting_lyric_desktop_text_x"),
          key: "desktopLyric.textPosition.x",
          labelPrefix: "setting_lyric_desktop_text_x",
          ids: ["left", "center", "right"]
        )
        textPosition(
          title: i18n.t("setting_lyric_desktop_text_y"),
          key: "desktopLyric.textPosition.y",
          labelPrefix: "setting_lyric_desktop_text_y",
          ids: ["top", "center", "bottom"]
        )
      }
      .disabled(true)
    }
  }

  private var themeColors: some View {
    LxSubTitle(title: i18n.t("setting_lyric_desktop_theme")) {
      HStack(spacing: 15) {
        ForEach(Self.themePresets, id: \.self) { hex in
          RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color(hex: hex))
            .frame(width: 20, height: 20)
            .overlay(
              RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(themeManager.color("c-border-background"), lineWidth: 1)
            )
        }
      }
    }
  }

  private func slider(
    title: String,
    key: String,
    range: ClosedRange<Double>,
    step: Double
  ) -> some View {
    LxSliderRow(
      title: title,
      value: Binding(
        get: { settings.double(key) },
        set: { settings.set(key, $0) }
      ),
      range: range,
      step: step
    )
  }

  private func textPosition(title: String, key: String, labelPrefix: String, ids: [String]) -> some View {
    LxSubTitle(title: title) {
      LxRadioGroup(
        options: ids.map { id in
          LxRadioOption(id: id, label: i18n.t("\(labelPrefix)_\(id)"))
        },
        selected: settings.string(key)
      ) { id in
        settings.set(key, id)
      }
    }
  }
}

// MARK: - 备份与恢复（settings/Backup/Part.tsx：列表导入/导出）

/// 导入复用 LxmcImportPicker + LxmcImporter（冲突覆盖/新建副本 alert，
/// 与 ListManageMenu 同语义）；导出全部 = default/love/自建列表 →
/// LxmcImporter.lxmcList（loved→"love" 映射）→ encodeAll → 临时文件分享。
struct BackupSettingsGroup: View {
  @EnvironmentObject private var library: UserLibraryStore
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  @State private var showImportPicker = false
  @State private var importConflict: LxmcList?
  @State private var importMessage: String?
  @State private var exportURL: URL?

  var body: some View {
    LxSection(title: i18n.t("setting_backup")) {
      LxSubTitle(title: i18n.t("setting_backup_part")) {
        HStack(spacing: 12) {
          actionButton(i18n.t("setting_backup_part_import_list")) {
            showImportPicker = true
          }
          actionButton(i18n.t("setting_backup_part_export_list")) {
            exportAll()
          }
        }
      }
    }
    .sheet(isPresented: $showImportPicker) {
      LxmcImportPicker(
        onPick: { url in
          showImportPicker = false
          handleImport(url)
        },
        onCancel: { showImportPicker = false }
      )
    }
    .alert(i18n.t("list_import"), isPresented: Binding(
      get: { importConflict != nil },
      set: { if !$0 { importConflict = nil } }
    )) {
      Button(i18n.t("list_import_part_button_confirm")) {
        if let list = importConflict { LxmcImporter.overwrite(list, in: library) }
        importConflict = nil
      }
      Button(i18n.t("list_import_part_button_copy")) {
        if let list = importConflict { LxmcImporter.copy(list, into: library) }
        importConflict = nil
      }
      Button(i18n.t("list_import_part_button_cancel"), role: .cancel) {
        importConflict = nil
      }
    } message: {
      Text(i18n.t("list_import_part_confirm", [
        "importName": importConflict?.name ?? "",
        "localName": localName(for: LxmcImporter.mappedListID(importConflict?.id ?? "")),
      ]))
    }
    .alert(i18n.t("list_import"), isPresented: Binding(
      get: { importMessage != nil },
      set: { if !$0 { importMessage = nil } }
    )) {
      Button(i18n.t("ok"), role: .cancel) { importMessage = nil }
    } message: {
      Text(importMessage ?? "")
    }
    .sheet(isPresented: Binding(
      get: { exportURL != nil },
      set: { if !$0 { exportURL = nil } }
    )) {
      if let exportURL {
        ShareSheet(items: [exportURL])
      }
    }
  }

  private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 14, weight: .medium))
        .foregroundColor(themeManager.color("c-primary"))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(themeManager.color("c-primary-light"))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private func handleImport(_ url: URL) {
    do {
      let data = try Data(contentsOf: url)
      let outcome = try LxmcImporter.importData(
        data, into: library,
        defaultName: i18n.t("list_name_default"),
        loveName: i18n.t("list_name_love")
      )
      switch outcome {
      case .imported:
        importMessage = i18n.t("setting_backup_part_import_list_tip_success")
      case .conflict(let list):
        importConflict = list
      }
    } catch {
      importMessage = i18n.t("list_import_tip__failed")
    }
  }

  private func localName(for id: String) -> String {
    switch id {
    case UserLibraryStore.defaultID: return i18n.t("list_name_default")
    case UserLibraryStore.loveID: return i18n.t("list_name_love")
    default: return library.playlist(id: id)?.name ?? ""
    }
  }

  /// 对照 ListManageMenu.exportAll：首两项 default/love + 自建列表。
  private func exportAll() {
    let lists = [library.defaultList, library.loveList] + library.userPlaylists
    do {
      let data = try LxmcCodec.encodeAll(lists.map {
        LxmcImporter.lxmcList(
          from: $0,
          defaultName: i18n.t("list_name_default"),
          loveName: i18n.t("list_name_love")
        )
      })
      let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("lx-music-lists.lxmc")
      try data.write(to: url, options: .atomic)
      exportURL = url
    } catch {
      importMessage = i18n.t("setting_backup_part_export_list_tip_failed")
    }
  }
}

// MARK: - 其他（settings/Other/index.tsx）

struct OtherSettingsGroup: View {
  @ObservedObject var container: AppContainer
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var dislike: DislikeStore

  @State private var cacheSizeText = ""
  @State private var showClearCacheConfirm = false
  @State private var otherMessage: String?
  @State private var metaCount = 0
  @State private var showDislikeEdit = false

  var body: some View {
    LxSection(title: i18n.t("setting_other")) {
      resourceCache
      metaCache
      dislikeList
      log
    }
    .onAppear {
      refreshCacheSize()
      metaCount = container.onlineService.cache.count
    }
    .alert(i18n.t("setting_other_cache_clear_btn"), isPresented: $showClearCacheConfirm) {
      Button(i18n.t("cancel"), role: .cancel) {}
      Button(i18n.t("list_remove_tip_button"), role: .destructive) {
        clearResourceCache()
      }
    } message: {
      Text(i18n.t("confirm_tip"))
    }
    .alert(i18n.t("setting_other"), isPresented: Binding(
      get: { otherMessage != nil },
      set: { if !$0 { otherMessage = nil } }
    )) {
      Button(i18n.t("ok"), role: .cancel) { otherMessage = nil }
    } message: {
      Text(otherMessage ?? "")
    }
    .sheet(isPresented: $showDislikeEdit) {
      DislikeEditSheet {
        otherMessage = i18n.t("setting__other_dislike_list_saved_tip")
      }
    }
  }

  // MARK: 资源缓存（ResourceCache.tsx：大小显示 + confirm 清除）

  /// 音乐缓存目录（若存在则求和计入；当前下载走 Documents，此目录预留）。
  static var musicCacheDirectory: URL? {
    FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
      .appendingPathComponent("MusicCache", isDirectory: true)
  }

  private var resourceCache: some View {
    LxSubTitle(title: i18n.t("setting__other_resource_cache")) {
      Text(i18n.t("setting_other_cache_size") + (cacheSizeText.isEmpty ? i18n.t("setting_other_cache_getting") : cacheSizeText))
        .font(.system(size: 13))
        .foregroundColor(themeManager.color("c-font"))
      actionButton(i18n.t("setting_other_cache_clear_btn")) {
        showClearCacheConfirm = true
      }
    }
  }

  private func refreshCacheSize() {
    var total = URLCache.shared.currentDiskUsage
    if let dir = Self.musicCacheDirectory,
       let files = try? FileManager.default.contentsOfDirectory(
         at: dir, includingPropertiesForKeys: [.fileSizeKey]
       ) {
      for file in files {
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        total += size
      }
    }
    cacheSizeText = Self.sizeFormate(total)
  }

  private func clearResourceCache() {
    URLCache.shared.removeAllCachedResponses()
    if let dir = Self.musicCacheDirectory {
      try? FileManager.default.removeItem(at: dir)
    }
    refreshCacheSize()
    otherMessage = i18n.t("setting_other_cache_clear_success_tip")
  }

  /// Android utils sizeFormate：1024 进制 B/KB/MB/GB，两位小数。
  static func sizeFormate(_ size: Int) -> String {
    let units = ["B", "KB", "MB", "GB", "TB"]
    var value = Double(max(0, size))
    var index = 0
    while value >= 1024, index < units.count - 1 {
      value /= 1024
      index += 1
    }
    if index == 0 { return "\(Int(value))B" }
    return String(format: "%.2f%@", value, units[index])
  }

  // MARK: 元数据缓存（MetaCache.tsx：计数 + 清除）

  /// OnlineSourceCache API 仅支持 removeAll（无 otherSource/lyric 分类），
  /// 裁定单清除按钮（iOS 缓存统一存在线源响应）。
  private var metaCache: some View {
    LxSubTitle(title: i18n.t("setting__other_meta_cache")) {
      Text(i18n.t("setting__other_other_source_label") + "\(metaCount)")
        .font(.system(size: 13))
        .foregroundColor(themeManager.color("c-font"))
      actionButton(i18n.t("setting_other_cache_clear_btn")) {
        container.onlineService.cache.removeAll()
        metaCount = container.onlineService.cache.count
        otherMessage = i18n.t("setting_other_cache_clear_success_tip")
      }
    }
  }

  // MARK: 不喜欢的歌曲规则（DislikeList.tsx，S7 启用）

  private var dislikeRuleCount: Int {
    dislike.rules.canonical.split(separator: "\n").count
  }

  private var dislikeList: some View {
    LxSubTitle(title: i18n.t("setting__other_dislike_list")) {
      VStack(alignment: .leading, spacing: 6) {
        Text(i18n.t("setting__other_dislike_list_label", ["num": "\(dislikeRuleCount)"]))
          .font(.system(size: 13))
          .foregroundColor(themeManager.color("c-font"))
        actionButton(i18n.t("setting_other_dislike_list_show_btn")) {
          showDislikeEdit = true
        }
      }
    }
  }

  // MARK: 错误日志（Log.tsx，iOS 无日志系统 → 置灰 Backlog）

  private var log: some View {
    LxSubTitle(title: i18n.t("setting_other_log")) {
      VStack(alignment: .leading, spacing: 6) {
        actionButton(i18n.t("setting_other_log_btn_show")) {}
          .disabled(true)
        Text("iOS 暂无日志系统（Backlog）")
          .font(.system(size: 11))
          .foregroundColor(themeManager.color("c-font-label"))
      }
    }
  }

  private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 14, weight: .medium))
        .foregroundColor(themeManager.color("c-primary"))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(themeManager.color("c-primary-light"))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

// MARK: - 软件更新（settings/Version.tsx）

/// 软件更新（settings/Version.tsx）：打开 VersionModal 真实检查更新（S7-T7）。
struct VersionSettingsGroup: View {
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var versionModel: VersionCheckModel

  private var currentVersion: String {
    let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    return "\(short) (\(build))"
  }

  var body: some View {
    LxSection(title: i18n.t("setting_version")) {
      LxSubTitle(title: i18n.t("version_tip_latest")) {
        Text(i18n.t("version_label_current_ver") + currentVersion)
          .font(.system(size: 14))
          .foregroundColor(themeManager.color("c-font"))
        Button {
          versionModel.openFromSettings()
        } label: {
          Text(i18n.t("setting_version_show_ver_modal"))
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(themeManager.color("c-primary"))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(themeManager.color("c-primary-light"))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
  }
}

// MARK: - 数据同步（settings/Sync/index.tsx + IsEnable.tsx）

/// Android 局域网同步：enable（host 空禁用）+ host 校验 /^https?:\/\/\S+/i
/// + authCode + 历史地址简版；开关驱动 SyncClient.start/stop，
/// auth 失败弹连接码确认框（对照 IsEnable.tsx ConfirmAlert）。
struct SyncSettingsGroup: View {
  @ObservedObject var syncClient: SyncClient
  @ObservedObject var modeSelection: SyncModeSelection
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  @State private var showHistory = false
  @State private var showHostError = false
  @State private var showAuthCodeAlert = false
  @State private var authCodeEntry = ""

  /// 对照 IsEnable.tsx addressRxp = /^https?:\/\/\S+/i。
  static func isValidHost(_ text: String) -> Bool {
    text.range(of: "^https?://\\S+", options: [.regularExpression, .caseInsensitive]) != nil
  }

  private var host: String { settings.string("sync.host") }
  private var isEnable: Bool { settings.bool("sync.enable") }
  private var history: [String] {
    (settings.value("sync.hostHistory") as? [String]) ?? []
  }

  /// IsEnable.tsx status 分支：blockedIp/authFailed 特判，其余 message 优先。
  private var statusText: String {
    guard isEnable else { return i18n.t("sync_status_disabled") }
    let status = syncClient.status
    switch status.message {
    case "Blocked IP": return i18n.t("setting_sync_code_blocked_ip")
    case "Auth failed": return i18n.t("setting_sync_code_fail")
    default:
      if !status.message.isEmpty { return status.message }
      return status.status ? i18n.t("setting_sync_status_enabled") : i18n.t("sync_status_disabled")
    }
  }

  var body: some View {
    LxSection(title: i18n.t("setting_sync")) {
      enableRow
      Text(i18n.t("setting_sync_status", ["status": statusText]))
        .font(.system(size: 13))
        .foregroundColor(themeManager.color("c-font-label"))
        .padding(.leading, 25)
      hostInput
      authCodeInput
      historyButton
    }
    .alert(i18n.t("setting_sync_host_label"), isPresented: $showHostError) {
      Button(i18n.t("ok"), role: .cancel) {}
    } message: {
      Text(i18n.t("setting_sync_host_value_error_tip"))
    }
    .alert(i18n.t("setting_sync_code_label"), isPresented: $showAuthCodeAlert) {
      TextField(i18n.t("setting_sync_code_input_tip"), text: $authCodeEntry)
      Button(i18n.t("ok")) {
        let code = authCodeEntry.trimmingCharacters(in: .whitespacesAndNewlines)
        authCodeEntry = ""
        settings.set("sync.authCode", code)
        startSync(authCode: code)
      }
      Button(i18n.t("cancel"), role: .cancel) { authCodeEntry = "" }
    }
    .onChange(of: syncClient.status.message) { message in
      if message == "Missing auth code" || message == "Auth failed" {
        showAuthCodeAlert = true
      }
    }
    .sheet(isPresented: $showHistory) {
      historySheet
    }
    .sheet(item: $modeSelection.request, onDismiss: { modeSelection.cancel() }) { request in
      SyncModeModal(request: request) { mode in
        modeSelection.choose(mode)
      }
    }
  }

  /// host 空禁用（CheckBoxItem disabled={!host}）；启用时记录历史地址。
  private var enableRow: some View {
    Toggle(isOn: Binding(
      get: { isEnable },
      set: { enable in
        settings.set("sync.enable", enable)
        if enable {
          addHistory(host)
          startSync(authCode: settings.string("sync.authCode"))
        } else {
          modeSelection.cancel()
          syncClient.stop()
        }
      }
    )) {
      Text(i18n.t("setting_sync_enable"))
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
    }
    .tint(themeManager.color("c-primary"))
    .padding(.leading, 25)
    .padding(.vertical, 4)
    .disabled(host.isEmpty)
  }

  private func startSync(authCode: String) {
    let host = host
    Task {
      do {
        try await syncClient.start(host: host, authCode: authCode.isEmpty ? nil : authCode)
      } catch let error as SyncClientError {
        if error == .missingAuthCode || error == .authFailed {
          showAuthCodeAlert = true
        }
      } catch {}
    }
  }

  private var hostInput: some View {
    LxInputRow(
      label: i18n.t("setting_sync_host_label"),
      value: host,
      placeholder: i18n.t("setting_sync_host_value_tip"),
      keyboard: .URL
    ) { text, callback in
      if Self.isValidHost(text) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        callback(trimmed)
        settings.set("sync.host", trimmed)
      } else {
        callback("")
        settings.set("sync.host", "")
        if !text.isEmpty { showHostError = true }
      }
    }
    .disabled(isEnable)
  }

  /// 连接码（Android 为连接时弹窗输入；iOS 裁定持久化存键备用）。
  private var authCodeInput: some View {
    LxInputRow(
      label: i18n.t("setting_sync_code_label"),
      value: settings.string("sync.authCode"),
      placeholder: i18n.t("setting_sync_code_input_tip")
    ) { text, callback in
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      callback(trimmed)
      settings.set("sync.authCode", trimmed)
    }
  }

  private var historyButton: some View {
    Button {
      showHistory = true
    } label: {
      Text(i18n.t("setting_sync_history"))
        .font(.system(size: 14, weight: .medium))
        .foregroundColor(themeManager.color("c-primary"))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(themeManager.color("c-primary-light"))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .padding(.leading, 25)
    .disabled(isEnable)
  }

  /// History.tsx 简版：行点击选用 + × 删除，空列表提示。
  /// iOS18 模拟器 sheet 内禁用 NavigationView/.toolbar，纯 HStack header。
  private var historySheet: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        Button {
          showHistory = false
        } label: {
          Image(systemName: "chevron.left")
            .font(.system(size: 18, weight: .semibold))
            .foregroundColor(themeManager.color("c-font"))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        Text(i18n.t("setting_sync_history_title"))
          .font(.system(size: 16))
          .foregroundColor(themeManager.color("c-font"))
          .lineLimit(1)
          .frame(maxWidth: .infinity)

        Color.clear.frame(width: 44, height: 44)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          if history.isEmpty {
            Text(i18n.t("setting_sync_history_empty"))
              .font(.system(size: 13))
              .foregroundColor(themeManager.color("c-font-label"))
              .frame(maxWidth: .infinity)
              .padding(.top, 20)
          } else {
            ForEach(Array(history.enumerated()), id: \.offset) { index, item in
              HStack {
                Button {
                  settings.set("sync.host", item)
                  showHistory = false
                } label: {
                  Text(item)
                    .font(.system(size: 14))
                    .foregroundColor(themeManager.color("c-font"))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button {
                  removeHistory(at: index)
                } label: {
                  Image(systemName: "xmark")
                    .font(.system(size: 12))
                    .foregroundColor(themeManager.color("c-font-label"))
                    .padding(5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
              }
              .padding(.vertical, 8)
              Rectangle()
                .fill(themeManager.color("c-border-background"))
                .frame(height: 1)
            }
          }
        }
        .padding(.horizontal, 15)
      }
    }
    .background(themeManager.color("c-app-background").ignoresSafeArea())
    .lxPresentationDetents([.medium, .large] as Set<LxDetent>)
  }

  private func addHistory(_ host: String) {
    guard !host.isEmpty else { return }
    var list = history
    list.removeAll { $0 == host }
    list.insert(host, at: 0)
    settings.set("sync.hostHistory", list)
  }

  private func removeHistory(at index: Int) {
    var list = history
    guard index < list.count else { return }
    list.remove(at: index)
    settings.set("sync.hostHistory", list)
  }
}

// MARK: - 关于（settings/About.tsx:24-40 四链接 + 许可协议入口）

struct AboutSettingsGroup: View {
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  @State private var showAboutPage = false
  @State private var showPact = false

  var body: some View {
    LxSection(title: i18n.t("setting_about")) {
      VStack(alignment: .leading, spacing: 10) {
        aboutText("本软件完全免费，代码已开源。开源地址：")
        link("https://github.com/lyswhut/lx-music-mobile", url: "https://github.com/lyswhut/lx-music-mobile#readme")
        aboutText("最新版下载地址：")
        link("GitHub Releases", url: "https://github.com/lyswhut/lx-music-mobile/releases")
        aboutText("软件的常见问题可转至：")
        link("移动版常见问题", url: "https://lyswhut.github.io/lx-music-doc/mobile/faq")
        aboutText("本软件没有客服，仔细、仔细、仔细地阅读常见问题后，仍有问题可到 GitHub 提交 Issue：")
        link("提交 Issue", url: "https://github.com/lyswhut/lx-music-mobile/issues?q=is%3Aissue+")
        aboutText("目前本项目的原始发布地址只有 GitHub，其他渠道均为第三方转载发布，可信度请自行鉴别。")

        HStack(spacing: 4) {
          Text("你已签署本软件的")
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font"))
          Button {
            showPact = true
          } label: {
            Text("许可协议")
              .font(.system(size: 14))
              .foregroundColor(themeManager.color("c-primary"))
              .underline()
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          Text("，协议的在线版本在")
            .font(.system(size: 14))
            .foregroundColor(themeManager.color("c-font"))
          link("这里", url: "https://github.com/lyswhut/lx-music-mobile#%E9%A1%B9%E7%9B%AE%E5%8D%8F%E8%AE%AE")
        }

        Button {
          showAboutPage = true
        } label: {
          Text("关于动听音悦")
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(themeManager.color("c-primary"))
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        aboutText("By: 落雪无痕")
      }
      .padding(.leading, 15)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .sheet(isPresented: $showAboutPage) {
      NavigationView {
        AboutView()
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button(i18n.t("cancel")) { showAboutPage = false }
            }
          }
      }
      .navigationViewStyle(.stack)
    }
    .sheet(isPresented: $showPact) {
      PactModal(onDismiss: { showPact = false }, onFirstAccept: {})
    }
  }

  private func aboutText(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 14))
      .foregroundColor(themeManager.color("c-font"))
      .fixedSize(horizontal: false, vertical: true)
  }

  private func link(_ title: String, url: String) -> some View {
    Button {
      if let u = URL(string: url) {
        UIApplication.shared.open(u)
      }
    } label: {
      Text(title)
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-primary"))
        .underline()
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

#Preview("列表设置") {
  let container = PreviewContainer.make()
  return ListSettingsGroup()
    .previewEnvironment(container)
}

#Preview("搜索设置") {
  let container = PreviewContainer.make()
  return SearchSettingsGroup()
    .previewEnvironment(container)
}

#Preview("桌面歌词设置") {
  let container = PreviewContainer.make()
  return LyricDesktopSettingsGroup()
    .previewEnvironment(container)
}

#Preview("备份设置") {
  let container = PreviewContainer.make()
  return BackupSettingsGroup()
    .previewEnvironment(container)
}

#Preview("其他设置") {
  let container = PreviewContainer.make()
  return OtherSettingsGroup(container: container)
    .previewEnvironment(container)
}

#Preview("版本设置") {
  let container = PreviewContainer.make()
  return VersionSettingsGroup()
    .previewEnvironment(container)
}

#Preview("同步设置") {
  let container = PreviewContainer.make()
  return SyncSettingsGroup(
    syncClient: container.syncClient,
    modeSelection: container.syncModeSelection
  )
    .previewEnvironment(container)
}

#Preview("关于设置") {
  let container = PreviewContainer.make()
  return AboutSettingsGroup()
    .previewEnvironment(container)
}
import SwiftUI

/// 播放设置组，对照 Android `settings/Player/index.tsx`：
/// 10 开关 + 最大缓存输入（MaxCache.tsx）+ 优先音质四档内联单选
/// （PlayHighQuality.tsx）。全部即时写 LxSettings。
struct PlayerSettingsGroup: View {
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var i18n: LxI18n
  @EnvironmentObject private var themeManager: LxThemeManager

  var body: some View {
    LxSection(title: i18n.t("setting_player")) {
      LxCheckRow(title: i18n.t("setting_play_save_play_time"), key: "player.isSavePlayTime")
      LxCheckRow(
        title: i18n.t("setting_play_auto_clean_played_list"),
        key: "player.isAutoCleanPlayedList",
        tip: i18n.t("setting_play_auto_clean_played_list_tip")
      )
      LxCheckRow(
        title: i18n.t("setting_play_handle_audio_focus"),
        key: "player.isHandleAudioFocus",
        tip: i18n.t("setting_play_handle_audio_focus_tip")
      )
      LxCheckRow(
        title: i18n.t("setting_play_audio_offload"),
        key: "player.isEnableAudioOffload",
        tip: i18n.t("setting_play_audio_offload_tip")
      )
      LxCheckRow(title: i18n.t("setting_play_show_bluetooth_lyric"), key: "player.isShowBluetoothLyric")
      LxCheckRow(title: i18n.t("setting_play_show_bluetooth_full_lyric"), key: "player.isShowBluetoothFullLyric")
      LxCheckRow(title: i18n.t("setting_play_show_notification_image"), key: "player.isShowNotificationImage")
      LxCheckRow(title: i18n.t("setting_play_show_translation"), key: "player.isShowLyricTranslation")
      LxCheckRow(title: i18n.t("setting_play_show_roma"), key: "player.isShowLyricRoma")
      LxCheckRow(title: i18n.t("setting_play_s2t"), key: "player.isS2t")

      maxCache
      playQuality
    }
  }

  // MARK: - 最大缓存（MaxCache.tsx：parseInt NaN/负→空串，上限 1GB 钳制）

  /// 对照 Android MAX_SIZE = 1024 * 1024 * 1024（标签沿用 MiB 文案）。
  static let maxCacheSize = 1024 * 1024 * 1024

  private var cacheDisplayValue: String {
    guard let size = Self.parseInt(settings.string("player.cacheSize")), size != 0 else {
      return ""
    }
    return String(size)
  }

  private var maxCache: some View {
    LxInputRow(
      label: i18n.t("setting_play_cache_size"),
      value: cacheDisplayValue,
      placeholder: i18n.t("setting_play_cache_size_no_cache"),
      keyboard: .numberPad
    ) { text, callback in
      var size = Self.parseInt(text)
      if size == nil || size! < 0 {
        size = nil
      } else if size! > Self.maxCacheSize {
        size = Self.maxCacheSize
      }
      let normalized = size.map(String.init) ?? ""
      callback(normalized)
      if settings.string("player.cacheSize") != normalized {
        settings.set("player.cacheSize", normalized)
      }
    }
    .padding(.top, 6)
  }

  /// JS parseInt 语义：跳过前导空白，可选符号 + 前导数字，其余忽略。
  static func parseInt(_ raw: String) -> Int? {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    var index = s.startIndex
    var negative = false
    if index < s.endIndex, s[index] == "-" || s[index] == "+" {
      negative = s[index] == "-"
      index = s.index(after: index)
    }
    var digits = ""
    while index < s.endIndex, s[index].isASCII, s[index].isNumber {
      digits.append(s[index])
      index = s.index(after: index)
    }
    guard let value = Int(digits) else { return nil }
    return negative ? -value : value
  }

  // MARK: - 优先音质（PlayHighQuality.tsx：flac24bit/flac/320k/128k）

  private var playQuality: some View {
    let current = settings.string("player.playQuality")
    return LxSubTitle(title: i18n.t("setting_play_play_quality")) {
      LxRadioGroup(
        options: [
          // Android PlayHighQuality.tsx 直接以音质 id 作为 label（全语言一致）。
          LxRadioOption(id: "flac24bit", label: "flac24bit"),
          LxRadioOption(id: "flac", label: "flac"),
          LxRadioOption(id: "320k", label: "320k"),
          LxRadioOption(id: "128k", label: "128k"),
        ],
        selected: current == "auto" ? "flac24bit" : current
      ) { id in
        settings.set("player.playQuality", id)
      }
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return PlayerSettingsGroup()
    .previewEnvironment(container)
}
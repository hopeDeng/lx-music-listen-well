import SwiftUI

/// 播放器设置弹窗（对照 Android `PlayDetail/components/SettingPopup/index.tsx:42-50`）五项：
/// 歌词进度开关 / 音量 0-100 / 倍速 60-200 step1 含重置 1x /
/// 歌词字号 100-300 step2 / 歌词对齐 left|center|right。全部即时写 LxSettings。
struct PlayerSettingPopup: View {
  @ObservedObject var playback: PlaybackController
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager
  @EnvironmentObject private var i18n: LxI18n
  @Environment(\.dismiss) private var dismiss

  private static let lyricProgressKey = "playDetail.isShowLyricProgressSetting"
  private static let lrcFontSizeKey = "playDetail.vertical.style.lrcFontSize"
  private static let alignKey = "playDetail.style.align"

  var body: some View {
    NavigationView {
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          lyricProgressRow
          volumeRow
          playbackRateRow
          lrcFontSizeRow
          alignRow
        }
        .padding(20)
      }
      .background(themeManager.color("c-app-background").ignoresSafeArea())
      .navigationTitle(i18n.t("play_detail_setting_title"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(i18n.t("cancel")) { dismiss() }
        }
      }
    }
    .navigationViewStyle(.stack)
    .lxPresentationDetents([.medium, .large] as Set<LxDetent>)
    .lxPresentationDragIndicator(true)
  }

  // MARK: - 歌词进度开关（SettingLyricProgress）

  private var lyricProgressRow: some View {
    Toggle(isOn: Binding(
      get: { settings.bool(Self.lyricProgressKey) },
      set: { settings.set(Self.lyricProgressKey, $0) }
    )) {
      Text(i18n.t("play_detail_setting_show_lyric_progress_setting"))
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
    }
    .tint(themeManager.color("c-primary"))
  }

  // MARK: - 音量 0-100（SettingVolume，绑 controller.volume 即时同步引擎）

  private var volumeRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      rowLabel(i18n.t("play_detail_setting_volume"), value: "\(Int((playback.volume * 100).rounded()))")
      Slider(
        value: Binding(
          get: { playback.volume * 100 },
          set: { playback.volume = $0 / 100 }
        ),
        in: 0...100
      )
      .tint(themeManager.color("c-primary"))
    }
  }

  // MARK: - 倍速 60-200 step1 + 重置 1x（SettingPlaybackRate.tsx:18-19）

  private var playbackRateRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        rowLabel(
          i18n.t("play_detail_setting_playback_rate"),
          value: String(format: "%.2f", playback.playbackRate)
        )
        Spacer()
        Button(i18n.t("play_detail_setting_playback_rate_reset")) {
          playback.playbackRate = 1
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundColor(themeManager.color("c-primary"))
        .buttonStyle(.plain)
      }
      Slider(
        value: Binding(
          get: { (playback.playbackRate * 100).rounded() },
          set: { playback.playbackRate = $0 / 100 }
        ),
        in: 60...200,
        step: 1
      )
      .tint(themeManager.color("c-primary"))
    }
  }

  // MARK: - 歌词字号 100-300 step2（SettingLrcFontSize）

  private var lrcFontSizeRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      rowLabel(
        i18n.t("play_detail_setting_lrc_font_size"),
        value: "\(Int(settings.double(Self.lrcFontSizeKey)))"
      )
      Slider(
        value: Binding(
          get: { settings.double(Self.lrcFontSizeKey) },
          set: { settings.set(Self.lrcFontSizeKey, Int($0)) }
        ),
        in: 100...300,
        step: 2
      )
      .tint(themeManager.color("c-primary"))
    }
  }

  // MARK: - 对齐三选（SettingLrcAlign.tsx:13-17）

  private var alignRow: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(i18n.t("play_detail_setting_lrc_align"))
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
      Picker("", selection: Binding(
        get: { settings.string(Self.alignKey) },
        set: { settings.set(Self.alignKey, $0) }
      )) {
        Text(i18n.t("play_detail_setting_lrc_align_left")).tag("left")
        Text(i18n.t("play_detail_setting_lrc_align_center")).tag("center")
        Text(i18n.t("play_detail_setting_lrc_align_right")).tag("right")
      }
      .pickerStyle(.segmented)
    }
  }

  private func rowLabel(_ title: String, value: String) -> some View {
    HStack(spacing: 8) {
      Text(title)
        .font(.system(size: 14))
        .foregroundColor(themeManager.color("c-font"))
      Text(value)
        .font(.system(size: 13))
        .foregroundColor(themeManager.color("c-font-label"))
    }
  }
}

#Preview {
  let container = PreviewContainer.make()
  return PlayerSettingPopup(playback: container.playback)
    .previewEnvironment(container)
}
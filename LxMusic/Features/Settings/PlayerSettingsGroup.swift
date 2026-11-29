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

struct SoundEffectSheet: View {
  @EnvironmentObject private var settings: LxSettings
  @EnvironmentObject private var themeManager: LxThemeManager
  @State private var draft = SoundEffectSettings()
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 0) {
      header
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          eqSection
          reverbSection
          surroundSection
          pitchSection
        }
        .padding(15)
      }
    }
    .background(themeManager.color("c-app-background"))
    .onAppear { draft = SoundEffectSettings(settings: settings) }
    .onChange(of: settings.revision) { _ in draft = SoundEffectSettings(settings: settings) }
  }

  private var header: some View {
    HStack {
      Text("音效设置")
        .font(.system(size: 16, weight: .semibold))
        .foregroundColor(themeManager.color("c-font"))
      Spacer()
      Button(i18n.t("done")) { dismiss() }
        .buttonStyle(.plain)
        .foregroundColor(themeManager.color("c-primary"))
    }
    .padding(.horizontal, 15)
    .frame(height: 48)
    .background(themeManager.color("c-content-background"))
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(themeManager.color("c-border-background"))
        .frame(height: 1)
    }
  }

  @EnvironmentObject private var i18n: LxI18n

  private var eqSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("均衡器")
          .font(.system(size: 15, weight: .semibold))
          .foregroundColor(themeManager.color("c-font"))
        Spacer()
        Button("重置") {
          for index in draft.eqGains.indices { draft.eqGains[index] = 0 }
          commit()
        }
        .buttonStyle(.plain)
        .foregroundColor(themeManager.color("c-primary"))
      }
      ForEach(Array(zip(SoundEffectKey.eqFrequencies.indices, SoundEffectKey.eqFrequencies)), id: \.1) { index, frequency in
        HStack(spacing: 8) {
          Text("\(frequency) Hz")
            .font(.system(size: 11))
            .foregroundColor(themeManager.color("c-font-label"))
            .frame(width: 48, alignment: .leading)
          Slider(
            value: Binding(
              get: { draft.eqGains[index] },
              set: { draft.eqGains[index] = $0; commit() }
            ),
            in: -15...15,
            step: 1
          )
          .tint(themeManager.color("c-primary"))
          Text(String(format: "%+.0f dB", draft.eqGains[index]))
            .font(.system(size: 11))
            .foregroundColor(themeManager.color("c-font-label"))
            .frame(width: 48, alignment: .trailing)
        }
      }
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          ForEach(SoundEffectCatalog.eqPresets) { preset in
            Button(preset.name) {
              draft.eqGains = preset.gains
              commit()
            }
            .font(.system(size: 12))
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(themeManager.color("c-button-background"))
            .foregroundColor(themeManager.color("c-button-font"))
            .clipShape(Capsule())
          }
        }
      }
    }
  }

  private var reverbSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("环境混响")
        .font(.system(size: 15, weight: .semibold))
        .foregroundColor(themeManager.color("c-font"))
      Menu {
        Button("关闭") {
          draft.convolutionFileName = ""
          commit()
        }
        ForEach(SoundEffectCatalog.reverbPresets) { preset in
          Button(preset.name) {
            draft.convolutionFileName = preset.fileName
            draft.mainGain = preset.mainGain
            draft.sendGain = preset.sendGain
            commit()
          }
        }
      } label: {
        HStack {
          Text(selectedReverbName)
            .font(.system(size: 14))
          Spacer()
          Image(systemName: "chevron.down")
            .font(.system(size: 12))
        }
        .foregroundColor(themeManager.color("c-font"))
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(themeManager.color("c-content-background"))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
      }
      gainSlider(title: "原声", value: Binding(
        get: { draft.mainGain },
        set: { draft.mainGain = $0; commit() }
      ))
      gainSlider(title: "混响", value: Binding(
        get: { draft.sendGain },
        set: { draft.sendGain = $0; commit() }
      ))
    }
  }

  private var surroundSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      Toggle("3D 环绕", isOn: Binding(
        get: { draft.pannerEnabled },
        set: { draft.pannerEnabled = $0; commit() }
      ))
      .tint(themeManager.color("c-primary"))
      .foregroundColor(themeManager.color("c-font"))
      HStack(spacing: 8) {
        Text("半径")
          .font(.system(size: 11))
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(width: 28)
        Slider(value: Binding(
          get: { draft.pannerRadius },
          set: { draft.pannerRadius = $0; commit() }
        ), in: 1...30, step: 1)
        .tint(themeManager.color("c-primary"))
        Text(String(format: "%.1f", draft.pannerRadius / 10))
          .font(.system(size: 11))
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(width: 30)
      }
      HStack(spacing: 8) {
        Text("速度")
          .font(.system(size: 11))
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(width: 28)
        Slider(value: Binding(
          get: { draft.pannerSpeed },
          set: { draft.pannerSpeed = $0; commit() }
        ), in: 1...50, step: 1)
        .tint(themeManager.color("c-primary"))
        Text(String(format: "%.1f", draft.pannerSpeed / 10))
          .font(.system(size: 11))
          .foregroundColor(themeManager.color("c-font-label"))
          .frame(width: 30)
      }
    }
  }

  private var pitchSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("音调")
          .font(.system(size: 15, weight: .semibold))
          .foregroundColor(themeManager.color("c-font"))
        Spacer()
        Button("重置") {
          draft.pitch = 1
          commit()
        }
        .buttonStyle(.plain)
        .foregroundColor(themeManager.color("c-primary"))
      }
      HStack(spacing: 8) {
        Text("0.50x")
          .font(.system(size: 11))
          .foregroundColor(themeManager.color("c-font-label"))
        Slider(value: Binding(
          get: { draft.pitch },
          set: { draft.pitch = $0; commit() }
        ), in: 0.5...1.5, step: 0.01)
        .tint(themeManager.color("c-primary"))
        Text("1.50x")
          .font(.system(size: 11))
          .foregroundColor(themeManager.color("c-font-label"))
      }
      Text(String(format: "当前 %.2fx", draft.pitch))
        .font(.system(size: 12))
        .foregroundColor(themeManager.color("c-font-label"))
    }
  }

  private var selectedReverbName: String {
    SoundEffectCatalog.reverbPreset(fileName: draft.convolutionFileName)?.name ?? "关闭"
  }

  private func gainSlider(title: String, value: Binding<Double>) -> some View {
    HStack(spacing: 8) {
      Text(title)
        .font(.system(size: 11))
        .foregroundColor(themeManager.color("c-font-label"))
        .frame(width: 28)
      Slider(value: value, in: 0...50, step: 1)
        .tint(themeManager.color("c-primary"))
      Text("\(Int(value.wrappedValue * 10))%")
        .font(.system(size: 11))
        .foregroundColor(themeManager.color("c-font-label"))
        .frame(width: 38, alignment: .trailing)
    }
  }

  private func commit() {
    draft.clamp()
    draft.write(to: settings)
  }
}

#Preview {
  let container = PreviewContainer.make()
  return PlayerSettingsGroup()
    .previewEnvironment(container)
}

#Preview("音效设置") {
  let container = PreviewContainer.make()
  return SoundEffectSheet()
    .previewEnvironment(container)
}

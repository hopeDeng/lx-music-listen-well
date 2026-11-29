import Foundation

/// Full-parity settings model ported from Android lx-music-mobile
/// `src/config/defaultSetting.ts`. Keys are identical to Android so backups
/// remain interoperable. `desktopLyric.*` keys are kept for settings UI
/// display parity (controls disabled on iOS, no desktop lyric mechanism).
/// Values persist in UserDefaults; reads fall back to defaultsMap.
@MainActor
final class LxSettings: ObservableObject {
  private let defaults: UserDefaults
  private let defaultsMap: [String: Any]
  @Published private(set) var revision = 0

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    var m: [String: Any] = [
      "version": "2.1",
      "common.isAutoTheme": false,
      "common.langId": NSNull(),
      "common.apiSource": "",
      "common.sourceNameType": "alias",
      "common.shareType": "system",
      "common.isAgreePact": false,
      "common.autoHidePlayBar": true,
      "common.drawerLayoutPosition": "right",
      "common.homePageScroll": true,
      "common.homePagination": true,
      "common.allowProgressBarSeek": true,
      "common.useSystemFileSelector": true,
      "common.alwaysKeepStatusbarHeight": false,

      "player.startupAutoPlay": false,
      "player.startupPushPlayDetailScreen": false,
      "player.togglePlayMethod": "listLoop",
      "player.playQuality": "128k",
      "player.isSavePlayTime": false,
      "player.volume": 1.0,
      "player.playbackRate": 1.0,
      "player.cacheSize": "1024",
      "player.timeoutExit": "",
      "player.timeoutExitPlayed": true,
      "player.isAutoCleanPlayedList": false,
      "player.isHandleAudioFocus": true,
      "player.isEnableAudioOffload": false,
      "player.isShowLyricTranslation": false,
      "player.isShowLyricRoma": false,
      "player.isShowNotificationImage": true,
      "player.isS2t": false,
      "player.isShowBluetoothLyric": false,
      "player.isShowBluetoothFullLyric": false,

      "player.soundEffect.convolution.fileName": "",
      "player.soundEffect.convolution.mainGain": 10,
      "player.soundEffect.convolution.sendGain": 0,
      "player.soundEffect.biquadFilter.hz31": 0,
      "player.soundEffect.biquadFilter.hz62": 0,
      "player.soundEffect.biquadFilter.hz125": 0,
      "player.soundEffect.biquadFilter.hz250": 0,
      "player.soundEffect.biquadFilter.hz500": 0,
      "player.soundEffect.biquadFilter.hz1000": 0,
      "player.soundEffect.biquadFilter.hz2000": 0,
      "player.soundEffect.biquadFilter.hz4000": 0,
      "player.soundEffect.biquadFilter.hz8000": 0,
      "player.soundEffect.biquadFilter.hz16000": 0,
      "player.soundEffect.panner.enable": false,
      "player.soundEffect.panner.soundR": 5,
      "player.soundEffect.panner.speed": 25,
      "player.soundEffect.pitchShifter.playbackRate": 1,

      "playDetail.style.align": "left",
      "playDetail.vertical.style.lrcFontSize": 210,
      "playDetail.horizontal.style.lrcFontSize": 220,
      "playDetail.isShowLyricProgressSetting": false,

      "desktopLyric.enable": false,
      "desktopLyric.isLock": false,
      "desktopLyric.width": 100,
      "desktopLyric.maxLineNum": 5,
      "desktopLyric.isSingleLine": false,
      "desktopLyric.showToggleAnima": true,
      "desktopLyric.position.x": 0,
      "desktopLyric.position.y": 0,
      "desktopLyric.textPosition.x": "left",
      "desktopLyric.textPosition.y": "top",
      "desktopLyric.style.fontSize": 180,
      "desktopLyric.style.opacity": 100,
      "desktopLyric.style.lyricUnplayColor": "rgba(255, 255, 255, 1)",
      "desktopLyric.style.lyricPlayedColor": "rgba(7, 197, 86, 1)",
      "desktopLyric.style.lyricShadowColor": "rgba(0, 0, 0, 0.6)",

      "search.isShowHotSearch": false,
      "search.isShowHistorySearch": false,

      "list.isClickPlayList": false,
      "list.isShowSource": true,
      "list.isShowAlbumName": false,
      "list.isShowInterval": true,
      "list.isSaveScrollLocation": true,
      "list.addMusicLocationType": "top",

      "download.fileName": "歌名 - 歌手",

      "dislike.list": "",

      "sync.enable": false,

      "theme.id": "green",
      "theme.lightId": "green",
      "theme.darkId": "black",
      "theme.hideBgDark": false,
      "theme.dynamicBg": false,
      "theme.fontShadow": false,
    ]
    // 使用新年皮肤（对照 defaultSetting.ts 尾部：1–2 月）
    if Calendar.current.component(.month, from: Date()) < 3 {
      m["theme.id"] = "happy_new_year"
      m["desktopLyric.style.lyricPlayedColor"] = "rgba(255, 18, 34, 1)"
    }
    defaultsMap = m
  }

  var backingDefaults: UserDefaults { defaults }

  func value(_ key: String) -> Any? { defaults.object(forKey: key) ?? defaultsMap[key] }
  func string(_ key: String) -> String { (value(key) as? String) ?? (defaultsMap[key] as? String) ?? "" }
  func bool(_ key: String) -> Bool { (value(key) as? Bool) ?? (defaultsMap[key] as? Bool) ?? false }
  func double(_ key: String) -> Double {
    if let d = value(key) as? Double { return d }
    if let i = value(key) as? Int { return Double(i) }
    return (defaultsMap[key] as? Double) ?? 0
  }
  func set(_ key: String, _ val: Any) {
    defaults.set(val, forKey: key)
    revision += 1
  }
}

enum SoundEffectKey {
  static let eqFrequencies = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
  static let convolutionFile = "player.soundEffect.convolution.fileName"
  static let convolutionMainGain = "player.soundEffect.convolution.mainGain"
  static let convolutionSendGain = "player.soundEffect.convolution.sendGain"
  static let pannerEnable = "player.soundEffect.panner.enable"
  static let pannerRadius = "player.soundEffect.panner.soundR"
  static let pannerSpeed = "player.soundEffect.panner.speed"
  static let pitch = "player.soundEffect.pitchShifter.playbackRate"

  static func eq(_ frequency: Int) -> String {
    "player.soundEffect.biquadFilter.hz\(frequency)"
  }
}

struct SoundEffectEQPreset: Identifiable, Equatable {
  let id: String
  let name: String
  let gains: [Double]
}

struct SoundEffectReverbPreset: Identifiable, Equatable {
  let id: String
  let name: String
  let fileName: String
  let mainGain: Double
  let sendGain: Double
}

enum SoundEffectCatalog {
  static let eqPresets: [SoundEffectEQPreset] = [
    SoundEffectEQPreset(id: "pop", name: "流行", gains: [6, 5, -3, -2, 5, 4, -4, -3, 6, 4]),
    SoundEffectEQPreset(id: "dance", name: "舞曲", gains: [4, 3, -4, -6, 0, 0, 3, 4, 4, 5]),
    SoundEffectEQPreset(id: "rock", name: "摇滚", gains: [7, 6, 2, 1, -3, -4, 2, 1, 4, 5]),
    SoundEffectEQPreset(id: "classical", name: "古典", gains: [6, 7, 1, 2, -1, 1, -4, -6, -7, -8]),
    SoundEffectEQPreset(id: "vocal", name: "人声", gains: [-5, -6, -4, -3, 3, 4, 5, 4, -3, -3]),
    SoundEffectEQPreset(id: "slow", name: "慢摇", gains: [5, 4, 2, 0, -2, 0, 3, 6, 7, 8]),
    SoundEffectEQPreset(id: "electronic", name: "电子", gains: [6, 5, 0, -5, -4, 0, 6, 8, 8, 7]),
    SoundEffectEQPreset(id: "subwoofer", name: "重低音", gains: [8, 7, 5, 4, 0, 0, 0, 0, 0, 0]),
    SoundEffectEQPreset(id: "soft", name: "柔和", gains: [-5, -5, -4, -4, 3, 2, 4, 4, 0, 0]),
  ]

  static let reverbPresets: [SoundEffectReverbPreset] = [
    SoundEffectReverbPreset(id: "telephone", name: "电话", fileName: "filter-telephone.wav", mainGain: 0, sendGain: 30),
    SoundEffectReverbPreset(id: "s2_r4_bd", name: "教堂", fileName: "s2_r4_bd.wav", mainGain: 18, sendGain: 9),
    SoundEffectReverbPreset(id: "bright_hall", name: "大厅", fileName: "bright-hall.wav", mainGain: 8, sendGain: 24),
    SoundEffectReverbPreset(id: "cinema_diningroom", name: "电影院", fileName: "cinema-diningroom.wav", mainGain: 6, sendGain: 23),
    SoundEffectReverbPreset(id: "dining_living_true_stereo", name: "餐厅", fileName: "dining-living-true-stereo.wav", mainGain: 6, sendGain: 18),
    SoundEffectReverbPreset(id: "living_bedroom_leveled", name: "卫生间", fileName: "living-bedroom-leveled.wav", mainGain: 6, sendGain: 21),
    SoundEffectReverbPreset(id: "spreader50_65ms", name: "室内", fileName: "spreader50-65ms.wav", mainGain: 10, sendGain: 25),
    SoundEffectReverbPreset(id: "s3_r1_bd", name: "立体声", fileName: "s3_r1_bd.wav", mainGain: 18, sendGain: 8),
    SoundEffectReverbPreset(id: "matrix_1", name: "矩阵混响（1）", fileName: "matrix-reverb1.wav", mainGain: 15, sendGain: 9),
    SoundEffectReverbPreset(id: "matrix_2", name: "矩阵混响（2）", fileName: "matrix-reverb2.wav", mainGain: 13, sendGain: 10),
    SoundEffectReverbPreset(id: "cardiod_35_10_spread", name: "心形扩散", fileName: "cardiod-35-10-spread.wav", mainGain: 18, sendGain: 6),
    SoundEffectReverbPreset(id: "tim_omni_35_10_magnetic", name: "磁性立体声", fileName: "tim-omni-35-10-magnetic.wav", mainGain: 10, sendGain: 2),
    SoundEffectReverbPreset(id: "feedback_spring", name: "反馈弹簧", fileName: "feedback-spring.wav", mainGain: 18, sendGain: 8),
  ]

  static func reverbPreset(fileName: String) -> SoundEffectReverbPreset? {
    reverbPresets.first { $0.fileName == fileName }
  }
}

struct SoundEffectSettings: Equatable {
  var eqGains: [Double]
  var convolutionFileName: String
  var mainGain: Double
  var sendGain: Double
  var pannerEnabled: Bool
  var pannerRadius: Double
  var pannerSpeed: Double
  var pitch: Double

  init(
    eqGains: [Double] = Array(repeating: 0, count: SoundEffectKey.eqFrequencies.count),
    convolutionFileName: String = "",
    mainGain: Double = 10,
    sendGain: Double = 0,
    pannerEnabled: Bool = false,
    pannerRadius: Double = 5,
    pannerSpeed: Double = 25,
    pitch: Double = 1
  ) {
    self.eqGains = eqGains
    self.convolutionFileName = convolutionFileName
    self.mainGain = mainGain
    self.sendGain = sendGain
    self.pannerEnabled = pannerEnabled
    self.pannerRadius = pannerRadius
    self.pannerSpeed = pannerSpeed
    self.pitch = pitch
    clamp()
  }

  @MainActor
  init(settings: LxSettings) {
    self.init(
      eqGains: SoundEffectKey.eqFrequencies.map { settings.double(SoundEffectKey.eq($0)) },
      convolutionFileName: settings.string(SoundEffectKey.convolutionFile),
      mainGain: settings.double(SoundEffectKey.convolutionMainGain),
      sendGain: settings.double(SoundEffectKey.convolutionSendGain),
      pannerEnabled: settings.bool(SoundEffectKey.pannerEnable),
      pannerRadius: settings.double(SoundEffectKey.pannerRadius),
      pannerSpeed: settings.double(SoundEffectKey.pannerSpeed),
      pitch: settings.double(SoundEffectKey.pitch)
    )
  }

  mutating func clamp() {
    if eqGains.count != SoundEffectKey.eqFrequencies.count {
      eqGains = Array(repeating: 0, count: SoundEffectKey.eqFrequencies.count)
    }
    eqGains = eqGains.map { min(max($0, -15), 15) }
    mainGain = min(max(mainGain, 0), 50)
    sendGain = min(max(sendGain, 0), 50)
    pannerRadius = min(max(pannerRadius, 1), 30)
    pannerSpeed = min(max(pannerSpeed, 1), 50)
    pitch = min(max(pitch, 0.5), 1.5)
  }

  @MainActor
  func write(to settings: LxSettings) {
    for (index, frequency) in SoundEffectKey.eqFrequencies.enumerated() {
      settings.set(SoundEffectKey.eq(frequency), eqGains[index])
    }
    settings.set(SoundEffectKey.convolutionFile, convolutionFileName)
    settings.set(SoundEffectKey.convolutionMainGain, mainGain)
    settings.set(SoundEffectKey.convolutionSendGain, sendGain)
    settings.set(SoundEffectKey.pannerEnable, pannerEnabled)
    settings.set(SoundEffectKey.pannerRadius, pannerRadius)
    settings.set(SoundEffectKey.pannerSpeed, pannerSpeed)
    settings.set(SoundEffectKey.pitch, pitch)
  }

  var usesEffects: Bool {
    eqGains.contains(where: { $0 != 0 })
      || !convolutionFileName.isEmpty
      || pannerEnabled
      || pitch != 1
  }
}
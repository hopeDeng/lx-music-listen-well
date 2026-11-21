import SwiftUI

struct LxRGBA: Equatable {
  var red: Double, green: Double, blue: Double, alpha: Double
  var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }
}

enum LxColorParser {
  static func parse(_ raw: String) -> LxRGBA? {
    let s = raw.trimmingCharacters(in: .whitespaces)
    if s.hasPrefix("#") {
      let hex = String(s.dropFirst())
      guard hex.count == 6, let v = UInt(hex, radix: 16) else { return nil }
      return LxRGBA(red: Double((v>>16)&0xFF)/255, green: Double((v>>8)&0xFF)/255, blue: Double(v&0xFF)/255, alpha: 1)
    }
    if s.hasPrefix("rgb") {
      let nums = s.filter { $0.isNumber || $0 == "." || $0 == "," }
        .split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
      guard nums.count >= 3 else { return nil }
      return LxRGBA(red: nums[0]/255, green: nums[1]/255, blue: nums[2]/255, alpha: nums.count >= 4 ? nums[3] : 1)
    }
    return nil
  }
}

struct LxRawTheme: Decodable {
  struct Config: Decodable {
    let themeColors: [String: String]
    let extInfo: [String: String]
  }
  let id: String
  let name: String
  let isDark: Bool
  let isCustom: Bool
  let config: Config
}

struct LxActiveTheme {
  let id: String
  let name: String
  let isDark: Bool
  let bgImageName: String?
  private let colors: [String: LxRGBA]

  init(raw: LxRawTheme) {
    id = raw.id; name = raw.name; isDark = raw.isDark
    let bg = raw.config.extInfo["bg-image"] ?? ""
    bgImageName = bg.isEmpty ? nil : bg
    var resolved = raw.config.themeColors
    // extInfo 中的 var(token) 引用解析
    for (k, v) in raw.config.extInfo {
      if v.hasPrefix("var(") {
        let token = String(v.dropFirst(4).dropLast())
        resolved[k] = raw.config.themeColors[token] ?? v
      } else {
        resolved[k] = v
      }
    }
    // 语义派生（对照 buildActiveThemeColors）
    let derivations: [String: String] = [
      "c-font": "c-850", "c-font-label": "c-450",
      "c-primary-font": "c-primary",
      "c-primary-font-hover": "c-primary-alpha-300",
      "c-primary-font-active": "c-primary-dark-100-alpha-200",
      "c-primary-background": "c-primary-light-400-alpha-700",
      "c-primary-background-hover": "c-primary-light-300-alpha-800",
      "c-primary-background-active": "c-primary-light-100-alpha-800",
      "c-primary-input-background": "c-primary-light-400-alpha-700",
      "c-button-font": "c-primary-alpha-100",
      "c-button-font-selected": "c-primary-dark-100-alpha-100",
      "c-button-background": "c-primary-light-400-alpha-700",
      "c-button-background-selected": "c-primary-alpha-600",
      "c-button-background-hover": "c-primary-light-300-alpha-600",
      "c-button-background-active": "c-primary-light-100-alpha-600",
      "c-list-header-border-bottom": "c-primary-alpha-900",
      "c-content-background": "c-primary-light-1000",
      "c-border-background": "c-primary-light-100-alpha-700",
    ]
    for (alias, source) in derivations { resolved[alias] = raw.config.themeColors[source] ?? resolved[source] ?? "" }
    var parsed: [String: LxRGBA] = [:]
    for (k, v) in resolved { if let c = LxColorParser.parse(v) { parsed[k] = c } }
    colors = parsed
  }

  func rgba(_ token: String) -> LxRGBA? { colors[token] }
  func color(_ token: String) -> Color? { colors[token]?.color }
}

enum LxThemeCatalog {
  static let all: [LxRawTheme] = {
    guard let url = Bundle.main.url(forResource: "themes", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let themes = try? JSONDecoder().decode([LxRawTheme].self, from: data) else { return [] }
    return themes
  }()
  static func raw(id: String) -> LxRawTheme? { all.first { $0.id == id } }
}
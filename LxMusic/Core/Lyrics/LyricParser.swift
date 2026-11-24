import Foundation

enum LyricParser {
  private static let tagPattern = try! NSRegularExpression(
    pattern: #"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]"#
  )

  static func parse(lyric: String, translation: String? = nil, roma: String? = nil) -> Lyric {
    let rawLines = lyric.components(separatedBy: .newlines)
    let translations = lineTextMap(translation)
    let romas = lineTextMap(roma)
    var lines: [LyricLine] = []
    var untimed: [String] = []

    for rawLine in rawLines {
      let line = rawLine.trimmingCharacters(in: .whitespaces)
      guard !line.isEmpty else { continue }
      let nsLine = line as NSString
      let matches = tagPattern.matches(in: line, range: NSRange(location: 0, length: nsLine.length))
      guard !matches.isEmpty else {
        if !isMetadata(line) { untimed.append(line) }
        continue
      }

      var textStart = 0
      var times: [TimeInterval] = []
      for match in matches {
        let minute = Double(nsLine.substring(with: match.range(at: 1))) ?? 0
        let second = Double(nsLine.substring(with: match.range(at: 2))) ?? 0
        var milliseconds = 0.0
        if match.range(at: 3).location != Int.max {
          let digits = nsLine.substring(with: match.range(at: 3))
          milliseconds = (Double(digits) ?? 0) / pow(10, Double(digits.count))
        }
        times.append(minute * 60 + second + milliseconds)
        textStart = max(textStart, match.range.location + match.range.length)
      }

      let text = nsLine.substring(from: textStart).trimmingCharacters(in: .whitespaces)
      guard !text.isEmpty, !isMetadata(text) else { continue }
      for time in times {
        lines.append(
          LyricLine(
            time: time,
            text: text,
            translation: translations[key(for: time)],
            roma: romas[key(for: time)]
          )
        )
      }
    }

    lines.sort { $0.time < $1.time }
    let plainText = lines.isEmpty ? (untimed.isEmpty ? nil : untimed.joined(separator: "\n")) : nil
    return Lyric(lines: lines, plainText: plainText, raw: lyric)
  }

  private static func lineTextMap(_ text: String?) -> [String: String] {
    guard let text, !text.isEmpty else { return [:] }
    let parsed = parse(lyric: text)
    var map: [String: String] = [:]
    for line in parsed.lines {
      map[key(for: line.time)] = line.text
    }
    return map
  }

  private static func key(for time: TimeInterval) -> String {
    String(Int((time * 1000).rounded()))
  }

  private static func isMetadata(_ text: String) -> Bool {
    text.hasPrefix("[") && text.hasSuffix("]")
  }
}

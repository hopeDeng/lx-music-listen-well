import Foundation

struct LyricLine: Equatable {
  let time: TimeInterval
  let text: String
  let translation: String?
  let roma: String?

  init(time: TimeInterval, text: String, translation: String? = nil, roma: String? = nil) {
    self.time = time
    self.text = text
    self.translation = translation
    self.roma = roma
  }
}

struct LyricPayload: Equatable {
  let lyric: String
  let translation: String?
  let roma: String?

  init(lyric: String, translation: String? = nil, roma: String? = nil) {
    self.lyric = lyric
    self.translation = translation
    self.roma = roma
  }
}

struct Lyric: Equatable {
  let lines: [LyricLine]
  let plainText: String?
  let raw: String?

  init(lines: [LyricLine], plainText: String? = nil, raw: String? = nil) {
    self.lines = lines
    self.plainText = plainText
    self.raw = raw
  }

  var isEmpty: Bool {
    lines.isEmpty && plainText?.isEmpty != false
  }
}

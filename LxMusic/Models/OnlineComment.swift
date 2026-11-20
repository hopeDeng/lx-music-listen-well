import Foundation

struct OnlineComment: Identifiable, Equatable {
  let id: String
  let text: String
  let userName: String
  let avatar: String?
  let timeStr: String?
  let location: String?
  let likedCount: Int
  let replyCount: Int
  let replies: [OnlineCommentReply]
  /// 评论配图 URL 列表（对照 Android Comment.images）。
  let images: [String]

  init?(
    id: String,
    text: String,
    userName: String,
    avatar: String?,
    timeStr: String?,
    location: String?,
    likedCount: Int,
    replyCount: Int,
    replies: [OnlineCommentReply],
    images: [String] = []
  ) {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    self.id = id
    self.text = text
    self.userName = userName
    self.avatar = avatar
    self.timeStr = timeStr
    self.location = location
    self.likedCount = likedCount
    self.replyCount = max(replyCount, replies.count)
    self.replies = replies
    self.images = images
  }

  init?(raw: [String: JSONValue]) {
    let text = raw["text"]?.stringValue ?? ""
    let replies = (raw["reply"]?.arrayValue ?? []).compactMap {
      OnlineCommentReply(raw: $0.objectValue ?? [:])
    }
    self.init(
      id: raw["id"]?.stringValue ?? UUID().uuidString,
      text: text,
      userName: raw["userName"]?.stringValue ?? "匿名用户",
      avatar: Self.url(raw["avatar"]),
      timeStr: raw["timeStr"]?.stringValue,
      location: raw["location"]?.stringValue,
      likedCount: raw["likedCount"]?.intValue ?? 0,
      replyCount: raw["replyNum"]?.intValue ?? 0,
      replies: replies,
      images: (raw["images"]?.arrayValue ?? []).compactMap {
        guard case .string(let url) = $0, !url.isEmpty else { return nil }
        return url
      }
    )
  }

  private static func url(_ value: JSONValue?) -> String? {
    guard let text = value?.stringValue, !text.isEmpty else { return nil }
    return text
  }
}

struct OnlineCommentReply: Identifiable, Equatable {
  let id: String
  let text: String
  let userName: String
  let timeStr: String?
  let likedCount: Int

  init?(
    id: String,
    text: String,
    userName: String,
    timeStr: String?,
    likedCount: Int
  ) {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    self.id = id
    self.text = text
    self.userName = userName
    self.timeStr = timeStr
    self.likedCount = likedCount
  }

  init?(raw: [String: JSONValue]) {
    self.init(
      id: raw["id"]?.stringValue ?? UUID().uuidString,
      text: raw["text"]?.stringValue ?? "",
      userName: raw["userName"]?.stringValue ?? "匿名用户",
      timeStr: raw["timeStr"]?.stringValue,
      likedCount: raw["likedCount"]?.intValue ?? 0
    )
  }
}

struct OnlineCommentPage: Equatable {
  let comments: [OnlineComment]
  let total: Int
  let page: Int
  let hasMore: Bool
}

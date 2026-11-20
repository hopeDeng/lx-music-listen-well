import Foundation
import SwiftUI

enum AccountLoginMethod: String, CaseIterable, Identifiable {
  case qrCode
  case password
  case cookie

  var id: String { rawValue }

  var title: String {
    switch self {
    case .qrCode: return "扫码登录"
    case .password: return "账号密码"
    case .cookie: return "Cookie 登录"
    }
  }

  var icon: String {
    switch self {
    case .qrCode: return "qrcode"
    case .password: return "person.text.rectangle"
    case .cookie: return "key"
    }
  }
}

struct AccountPlatform: Identifiable, Equatable {
  let id: String
  let name: String
  let detail: String
  let icon: String
  let colors: [Color]
  let methods: [AccountLoginMethod]
  let loginHint: String

  static let all: [AccountPlatform] = [
    AccountPlatform(
      id: "tx",
      name: "QQ 音乐",
      detail: "扫码、账号密码或 Cookie",
      icon: "music.note",
      colors: [Color(hex: 0x31C27C), Color(hex: 0x1E9E64)],
      methods: [.qrCode, .password, .cookie],
      loginHint: "扫码或账号密码登录会自动更新服务端 Cookie"
    ),
    AccountPlatform(
      id: "wy",
      name: "网易云音乐",
      detail: "使用 Cookie 登录",
      icon: "cloud",
      colors: [Color(hex: 0xFF5C7C), Color(hex: 0xE6456A)],
      methods: [.cookie],
      loginHint: "在浏览器登录网易云音乐后复制 Cookie"
    ),
    AccountPlatform(
      id: "kw",
      name: "酷我音乐",
      detail: "使用 Cookie 登录",
      icon: "waveform",
      colors: [Color(hex: 0xFF9F45), Color(hex: 0xE07E22)],
      methods: [.cookie],
      loginHint: "在浏览器登录酷我音乐后复制 Cookie"
    ),
    AccountPlatform(
      id: "kg",
      name: "酷狗音乐",
      detail: "使用 Cookie 登录",
      icon: "music.note.list",
      colors: [Color(hex: 0x3B82F6), Color(hex: 0x06B6D4)],
      methods: [.cookie],
      loginHint: "在浏览器登录酷狗音乐后复制 Cookie"
    ),
    AccountPlatform(
      id: "mg",
      name: "咪咕音乐",
      detail: "使用 Cookie 登录",
      icon: "dot.radiowaves.left.and.right",
      colors: [Color(hex: 0x8B5CF6), Color(hex: 0x5B8CFF)],
      methods: [.cookie],
      loginHint: "在浏览器登录咪咕音乐后复制 Cookie"
    ),
  ]

  static func platform(for source: String) -> AccountPlatform? {
    all.first { $0.id == source }
  }
}

struct BoundPlatformAccount: Codable, Equatable, Identifiable {
  var id: String { source }
  let source: String
  let platformName: String
  let accountName: String
  let method: String
  let boundAt: Date
}

@MainActor
final class AccountStore: ObservableObject {
  static let storageKey = "account.binding"
  static let baseURLKey = "account.service.base"
  static let defaultBaseURL = "http://iecoxe.top:3000"

  @Published private(set) var bound: BoundPlatformAccount?

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    if let data = defaults.data(forKey: Self.storageKey),
       let account = try? JSONDecoder().decode(BoundPlatformAccount.self, from: data) {
      bound = account
    }
  }

  var isBound: Bool { bound != nil }

  var boundSource: String? { bound?.source }

  var displayName: String {
    guard let bound, !bound.accountName.isEmpty else { return "点绑定平台账号" }
    return bound.accountName
  }

  var platformLabel: String {
    bound?.platformName ?? "未绑定"
  }

  var avatarText: String {
    guard let bound, let first = bound.accountName.first else { return "动" }
    return String(first)
  }

  func bind(platform: AccountPlatform, accountName: String, method: AccountLoginMethod) {
    let trimmed = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
    let account = BoundPlatformAccount(
      source: platform.id,
      platformName: platform.name,
      accountName: trimmed.isEmpty ? platform.name : trimmed,
      method: method.rawValue,
      boundAt: Date()
    )
    bound = account
    save()
  }

  func unbind() {
    bound = nil
    defaults.removeObject(forKey: Self.storageKey)
  }

  private func save() {
    guard let bound, let data = try? JSONEncoder().encode(bound) else { return }
    defaults.set(data, forKey: Self.storageKey)
  }
}

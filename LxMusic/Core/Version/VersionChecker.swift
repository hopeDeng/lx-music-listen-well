import Foundation

/// 对照 Android utils/version.js + core/version.ts：8 URL 顺序回退检查更新。
enum VersionChecker {
  struct History: Equatable {
    let version: String
    let desc: String
  }

  struct Info: Equatable {
    let version: String
    let desc: String
    let history: [History]
  }

  enum Source {
    case direct
    case npm
  }

  struct Endpoint {
    let url: String
    let source: Source
  }

  enum CheckError: Error {
    case invalidPayload
    case allEndpointsFailed
  }

  static let endpoints: [Endpoint] = [
    Endpoint(url: "https://raw.githubusercontent.com/lyswhut/lx-music-mobile/master/publish/version.json", source: .direct),
    Endpoint(url: "https://registry.npmjs.org/lx-music-mobile-version-info/latest", source: .npm),
    Endpoint(url: "https://cdn.jsdelivr.net/gh/lyswhut/lx-music-mobile/publish/version.json", source: .direct),
    Endpoint(url: "https://fastly.jsdelivr.net/gh/lyswhut/lx-music-mobile/publish/version.json", source: .direct),
    Endpoint(url: "https://gcore.jsdelivr.net/gh/lyswhut/lx-music-mobile/publish/version.json", source: .direct),
    Endpoint(url: "https://registry.npmmirror.com/lx-music-mobile-version-info/latest", source: .npm),
    Endpoint(url: "https://gitee.com/lyswhut/lx-music-mobile-versions/raw/master/version.json", source: .direct),
    Endpoint(url: "http://cdn.stsky.cn/lx-music/mobile/version.json", source: .direct),
  ]

  /// 逐段数值比较；非数字字符按 Android compareVer 规则替换为负数（低于任何正式版本）。
  static func compareVer(_ current: String, _ target: String) -> Int {
    func parts(_ ver: String) -> [Int] {
      var fixed = ""
      for ch in ver {
        if ("0"..."9").contains(ch) || ch == "." {
          fixed.append(ch)
        } else {
          let lower = String(ch).lowercased()
          let code = lower.unicodeScalars.first.map { Int($0.value) } ?? 0
          fixed += ".\(code - 2_147_483_647)."
        }
      }
      return fixed.split(separator: ".", omittingEmptySubsequences: false).map { piece in
        guard let n = Int(piece) else { return 0 }
        return Int(Int32(truncatingIfNeeded: n))
      }
    }
    let a = parts(current)
    let b = parts(target)
    for i in 0..<max(a.count, b.count) {
      let x = i < a.count ? a[i] : 0
      let y = i < b.count ? b[i] : 0
      if x > y { return 1 }
      if x < y { return -1 }
    }
    return 0
  }

  static func isLatest(current: String, remote: String) -> Bool {
    compareVer(current, remote) != -1
  }

  static func parse(_ text: String, source: Source) throws -> Info {
    guard let data = text.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw CheckError.invalidPayload
    }
    var payload = obj
    if source == .npm {
      guard let inner = obj["versionInfo"] as? String,
            let innerData = inner.data(using: .utf8),
            let innerObj = try? JSONSerialization.jsonObject(with: innerData) as? [String: Any] else {
        throw CheckError.invalidPayload
      }
      payload = innerObj
    }
    guard let version = payload["version"] as? String, !version.isEmpty else {
      throw CheckError.invalidPayload
    }
    let history = (payload["history"] as? [[String: Any]] ?? []).compactMap { item -> History? in
      guard let v = item["version"] as? String else { return nil }
      return History(version: v, desc: item["desc"] as? String ?? "")
    }
    return Info(version: version, desc: payload["desc"] as? String ?? "", history: history)
  }

  static func toggledIgnore(current: String, remote: String) -> String? {
    current == remote ? nil : remote
  }

  static func shouldAutoShowModal(remoteVersion: String, ignoredVersion: String) -> Bool {
    remoteVersion != ignoredVersion
  }

  static func shouldShowUnknownTip(lastTipTime: Double, now: Double) -> Bool {
    now - lastTipTime >= 7 * 86400
  }

  /// 每 URL 最多尝试 3 次（对照 utils/version.js request 的 retryNum 语义），失败回退下一 URL。
  static func fetchVersionInfo(fetch: (URL) async throws -> String) async throws -> Info {
    var lastError: Error = CheckError.allEndpointsFailed
    for endpoint in endpoints {
      guard let url = URL(string: endpoint.url) else { continue }
      for _ in 0..<3 {
        do {
          let text = try await fetch(url)
          return try parse(text, source: endpoint.source)
        } catch {
          lastError = error
        }
      }
    }
    throw lastError
  }
}

/// core/version.ts checkUpdate 的状态机：checking/idle/error + isLatest/isUnknown，
/// ignore_version 与 unknown-toast 7 天节流持久化在 LxSettings。
@MainActor
final class VersionCheckModel: ObservableObject {
  enum Status {
    case checking
    case idle
    case error
  }

  @Published private(set) var status: Status = .idle
  @Published private(set) var isLatest = false
  @Published private(set) var isUnknown = false
  @Published private(set) var newVersion: VersionChecker.Info?
  @Published var showSheet = false
  @Published var toast: String?

  private let settings: LxSettings
  private let i18n: LxI18n
  private let session: URLSession

  init(settings: LxSettings, i18n: LxI18n) {
    self.settings = settings
    self.i18n = i18n
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 10
    config.timeoutIntervalForResource = 10
    session = URLSession(configuration: config)
  }

  var currentVersion: String {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
  }

  var ignoredVersion: String { settings.string("ignore_version") }

  func openFromSettings() {
    showSheet = true
    if newVersion == nil, status != .checking {
      Task { await checkUpdate() }
    }
  }

  func checkUpdate() async {
    status = .checking
    isLatest = false
    isUnknown = false
    let info: VersionChecker.Info
    do {
      info = try await VersionChecker.fetchVersionInfo { [session] url in
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
          throw URLError(.badServerResponse)
        }
        return String(decoding: data, as: UTF8.self)
      }
    } catch {
      info = VersionChecker.Info(version: "0.0.0", desc: "", history: [])
    }
    newVersion = info
    if info.version == "0.0.0" {
      isUnknown = true
      status = .error
    } else {
      status = .idle
      isLatest = VersionChecker.isLatest(current: currentVersion, remote: info.version)
    }

    guard !isLatest else { return }
    if isUnknown {
      let now = Date().timeIntervalSince1970
      if VersionChecker.shouldShowUnknownTip(lastTipTime: settings.double("ignore_version_fail_tip_time"), now: now) {
        settings.set("ignore_version_fail_tip_time", now)
        toast = i18n.t("version_tip_unknown")
      }
    } else if VersionChecker.shouldAutoShowModal(remoteVersion: info.version, ignoredVersion: ignoredVersion) {
      showSheet = true
    }
  }

  func toggleIgnore() {
    guard let remote = newVersion?.version else { return }
    settings.set("ignore_version", VersionChecker.toggledIgnore(current: ignoredVersion, remote: remote) ?? "")
  }
}
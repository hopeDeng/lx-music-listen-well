import Foundation
import XCTest
@testable import LxMusic

final class VersionCheckerTests: XCTestCase {

  // MARK: - compareVer（对照 utils/index.ts compareVer）

  func testCompareVerEqual() {
    XCTAssertEqual(VersionChecker.compareVer("1.2.3", "1.2.3"), 0)
  }

  func testCompareVerNumericNotLexicographic() {
    XCTAssertEqual(VersionChecker.compareVer("1.2.3", "1.10.0"), -1)
    XCTAssertEqual(VersionChecker.compareVer("1.10.0", "1.9.9"), 1)
  }

  func testCompareVerPadsMissingComponentsWithZero() {
    XCTAssertEqual(VersionChecker.compareVer("1.2", "1.2.0"), 0)
    XCTAssertEqual(VersionChecker.compareVer("1.2.1", "1.2"), 1)
  }

  func testCompareVerNonNumericIsLowerVersion() {
    XCTAssertEqual(VersionChecker.compareVer("1.0.0-beta", "1.0.0"), -1)
    XCTAssertEqual(VersionChecker.compareVer("1.0.0", "1.0.0-beta"), 1)
  }

  // MARK: - isLatest（当前版本 >= 远端即最新；当前 app 版本 0.1.0）

  func testIsLatestWhenRemoteNewer() {
    XCTAssertFalse(VersionChecker.isLatest(current: "0.1.0", remote: "1.9.0"))
  }

  func testIsLatestWhenEqual() {
    XCTAssertTrue(VersionChecker.isLatest(current: "0.1.0", remote: "0.1.0"))
  }

  func testIsLatestWhenCurrentNewer() {
    XCTAssertTrue(VersionChecker.isLatest(current: "2.0.0", remote: "1.9.0"))
  }

  // MARK: - direct 解析 {version,desc,history}

  func testParseDirectPayload() throws {
    let json = """
    {"version":"1.9.0","desc":"- 更新xxx\\n- 修复yyy","history":[{"version":"1.8.0","desc":"old"}]}
    """
    let info = try VersionChecker.parse(json, source: .direct)
    XCTAssertEqual(info.version, "1.9.0")
    XCTAssertEqual(info.desc, "- 更新xxx\n- 修复yyy")
    XCTAssertEqual(info.history, [VersionChecker.History(version: "1.8.0", desc: "old")])
  }

  func testParseDirectWithoutHistoryOrDesc() throws {
    let info = try VersionChecker.parse(#"{"version":"1.9.0"}"#, source: .direct)
    XCTAssertEqual(info.version, "1.9.0")
    XCTAssertEqual(info.desc, "")
    XCTAssertTrue(info.history.isEmpty)
  }

  func testParseDirectMissingVersionThrows() {
    XCTAssertThrowsError(try VersionChecker.parse(#"{"desc":"x"}"#, source: .direct))
    XCTAssertThrowsError(try VersionChecker.parse("not json", source: .direct))
  }

  // MARK: - npm 解析 {versionInfo: "<json string>"}（对照 utils/version.js getNpmPkgInfo）

  func testParseNpmPayload() throws {
    let inner = #"{"version":"1.9.0","desc":"d","history":[{"version":"1.8.0","desc":"h"}]}"#
    let payload = try JSONSerialization.data(withJSONObject: ["versionInfo": inner])
    let text = String(decoding: payload, as: UTF8.self)
    let info = try VersionChecker.parse(text, source: .npm)
    XCTAssertEqual(info.version, "1.9.0")
    XCTAssertEqual(info.desc, "d")
    XCTAssertEqual(info.history, [VersionChecker.History(version: "1.8.0", desc: "h")])
  }

  func testParseNpmMissingVersionInfoThrows() {
    XCTAssertThrowsError(try VersionChecker.parse(#"{"version":"1.9.0"}"#, source: .npm))
  }

  func testParseNpmInnerMissingVersionThrows() {
    let payload = try! JSONSerialization.data(withJSONObject: ["versionInfo": #"{"desc":"x"}"#])
    XCTAssertThrowsError(try VersionChecker.parse(String(decoding: payload, as: UTF8.self), source: .npm))
  }

  // MARK: - 8 URL 顺序与类型（对照 utils/version.js address）

  func testEndpointList() {
    let expected: [(String, VersionChecker.Source)] = [
      ("https://raw.githubusercontent.com/lyswhut/lx-music-mobile/master/publish/version.json", .direct),
      ("https://registry.npmjs.org/lx-music-mobile-version-info/latest", .npm),
      ("https://cdn.jsdelivr.net/gh/lyswhut/lx-music-mobile/publish/version.json", .direct),
      ("https://fastly.jsdelivr.net/gh/lyswhut/lx-music-mobile/publish/version.json", .direct),
      ("https://gcore.jsdelivr.net/gh/lyswhut/lx-music-mobile/publish/version.json", .direct),
      ("https://registry.npmmirror.com/lx-music-mobile-version-info/latest", .npm),
      ("https://gitee.com/lyswhut/lx-music-mobile-versions/raw/master/version.json", .direct),
      ("http://cdn.stsky.cn/lx-music/mobile/version.json", .direct),
    ]
    XCTAssertEqual(VersionChecker.endpoints.count, 8)
    for (endpoint, exp) in zip(VersionChecker.endpoints, expected) {
      XCTAssertEqual(endpoint.url, exp.0)
      XCTAssertEqual(endpoint.source, exp.1)
    }
  }

  // MARK: - ignore_version 语义

  func testToggleIgnoreSetsThenClears() {
    XCTAssertEqual(VersionChecker.toggledIgnore(current: "", remote: "1.9.0"), "1.9.0")
    XCTAssertNil(VersionChecker.toggledIgnore(current: "1.9.0", remote: "1.9.0"))
  }

  func testAutoShowModalSuppressedForIgnoredVersion() {
    XCTAssertFalse(VersionChecker.shouldAutoShowModal(remoteVersion: "1.9.0", ignoredVersion: "1.9.0"))
    XCTAssertTrue(VersionChecker.shouldAutoShowModal(remoteVersion: "1.9.0", ignoredVersion: "1.8.0"))
    XCTAssertTrue(VersionChecker.shouldAutoShowModal(remoteVersion: "1.9.0", ignoredVersion: ""))
  }

  // MARK: - unknown toast 7 天节流（注入 now，秒级时间戳）

  func testUnknownTipThrottledWithin7Days() {
    let now = 1_800_000_000.0
    XCTAssertFalse(VersionChecker.shouldShowUnknownTip(lastTipTime: now - 6 * 86400, now: now))
    XCTAssertFalse(VersionChecker.shouldShowUnknownTip(lastTipTime: now, now: now))
  }

  func testUnknownTipShownAfter7DaysOrNever() {
    let now = 1_800_000_000.0
    XCTAssertTrue(VersionChecker.shouldShowUnknownTip(lastTipTime: now - 7 * 86400, now: now))
    XCTAssertTrue(VersionChecker.shouldShowUnknownTip(lastTipTime: 0, now: now))
  }

  // MARK: - 顺序回退 + 每 URL ≤3 次尝试

  private actor FetchLog {
    private(set) var attempts: [String: Int] = [:]
    var failures: [String: Int] = [:]
    var bodies: [String: String] = [:]

    func record(_ url: String) -> Int {
      let n = (attempts[url] ?? 0) + 1
      attempts[url] = n
      return n
    }

    func setFailures(_ url: String, _ n: Int) { failures[url] = n }
    func setBody(_ url: String, _ body: String) { bodies[url] = body }

    func fetch(_ url: URL) async throws -> String {
      let key = url.absoluteString
      let n = record(key)
      if n <= (failures[key] ?? 0) { throw URLError(.timedOut) }
      guard let body = bodies[key] else { throw URLError(.badServerResponse) }
      return body
    }
  }

  func testFetchRetriesUpTo3PerURLThenSucceeds() async throws {
    let log = FetchLog()
    let first = VersionChecker.endpoints[0].url
    await log.setFailures(first, 2)
    await log.setBody(first, #"{"version":"1.9.0","desc":"d"}"#)
    let info = try await VersionChecker.fetchVersionInfo { try await log.fetch($0) }
    XCTAssertEqual(info.version, "1.9.0")
    let attempts = await log.attempts
    XCTAssertEqual(attempts[first], 3)
    XCTAssertEqual(attempts.count, 1)
  }

  func testFetchFallsThroughToNextURLAfter3Failures() async throws {
    let log = FetchLog()
    let first = VersionChecker.endpoints[0].url
    let second = VersionChecker.endpoints[1].url
    await log.setFailures(first, 3)
    let inner = #"{"version":"2.0.0","desc":"npm"}"#
    let payload = try JSONSerialization.data(withJSONObject: ["versionInfo": inner])
    await log.setBody(second, String(decoding: payload, as: UTF8.self))
    let info = try await VersionChecker.fetchVersionInfo { try await log.fetch($0) }
    XCTAssertEqual(info.version, "2.0.0")
    let attempts = await log.attempts
    XCTAssertEqual(attempts[first], 3)
    XCTAssertEqual(attempts[second], 1)
  }

  func testFetchInvalidPayloadFallsThrough() async throws {
    let log = FetchLog()
    let first = VersionChecker.endpoints[0].url
    let second = VersionChecker.endpoints[1].url
    await log.setBody(first, #"{"desc":"no version"}"#)
    let inner = #"{"version":"2.0.0"}"#
    let payload = try JSONSerialization.data(withJSONObject: ["versionInfo": inner])
    await log.setBody(second, String(decoding: payload, as: UTF8.self))
    let info = try await VersionChecker.fetchVersionInfo { try await log.fetch($0) }
    XCTAssertEqual(info.version, "2.0.0")
    let attempts = await log.attempts
    XCTAssertEqual(attempts[first], 3)
  }

  func testFetchAllFailThrowsAfter24Attempts() async {
    let log = FetchLog()
    for endpoint in VersionChecker.endpoints {
      await log.setFailures(endpoint.url, 3)
    }
    do {
      _ = try await VersionChecker.fetchVersionInfo { try await log.fetch($0) }
      XCTFail("expected throw")
    } catch {}
    let attempts = await log.attempts
    XCTAssertEqual(attempts.count, 8)
    XCTAssertEqual(attempts.values.reduce(0, +), 24)
  }
}
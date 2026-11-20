import XCTest
@testable import LxMusic

@MainActor
final class AccountStoreTests: XCTestCase {
  func testBindPersistsAndUnbinds() {
    let defaults = UserDefaults(suiteName: "AccountStoreTests.\(UUID().uuidString)")!
    let store = AccountStore(defaults: defaults)

    XCTAssertFalse(store.isBound)
    XCTAssertEqual(store.displayName, "点绑定平台账号")
    XCTAssertEqual(store.platformLabel, "未绑定")

    store.bind(platform: AccountPlatform.all[0], accountName: "  12345  ", method: .qrCode)

    XCTAssertEqual(store.boundSource, "tx")
    XCTAssertEqual(store.displayName, "12345")
    XCTAssertEqual(store.platformLabel, "QQ 音乐")

    let reloaded = AccountStore(defaults: defaults)
    XCTAssertEqual(reloaded.bound?.accountName, "12345")
    XCTAssertEqual(reloaded.bound?.method, AccountLoginMethod.qrCode.rawValue)

    reloaded.unbind()
    XCTAssertFalse(AccountStore(defaults: defaults).isBound)
  }

  func testPlatformLoginMethods() {
    XCTAssertEqual(
      AccountPlatform.platform(for: "tx")?.methods,
      [.qrCode, .password, .cookie]
    )
    XCTAssertEqual(AccountPlatform.platform(for: "wy")?.methods, [.cookie])
    XCTAssertNil(AccountPlatform.platform(for: "unknown"))
  }

  func testLoginScanURLUsesPlatformPath() {
    let service = PlatformAccountService(baseURL: "http://localhost:3000/")
    XCTAssertEqual(service.loginScanURL(source: "tx")?.path, "/v1/qq/login_scan")
  }
}

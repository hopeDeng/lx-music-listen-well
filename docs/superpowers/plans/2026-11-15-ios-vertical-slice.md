# iOS 纵向切片实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 用原生 Swift 打通「示例歌曲 → JavaScriptCore 音源脚本 → 播放 URL → AVPlayer 播放 + 后台/锁屏控制」的完整链路。

**Architecture:** 新建 XcodeGen 工程；`SourceRuntime` 在串行队列上用 `JSContext` 加载 `user-api-preload.js` 与用户脚本，Swift 实现宿主函数（HTTP、定时器、Base64、MD5、AES、RSA）；`PlayerEngine` 基于 AVPlayer 并接入 Now Playing；SwiftUI 提供歌单、迷你播放器与脚本导入。

**Tech Stack:** Swift 5.9、SwiftUI、UIKit 互操作、JavaScriptCore、AVFoundation、MediaPlayer、CommonCrypto、Security、XcodeGen、XCTest。

---

## 文件结构

- `project.yml`：XcodeGen 工程定义
- `LxMusic/App/`：`LxMusicApp.swift`、`AppContainer.swift`、`RootView.swift`
- `LxMusic/Core/Crypto/`：`CryptoPrimitives.swift`、`AESCipher.swift`、`RSACipher.swift`
- `LxMusic/Core/Network/`：`HTTPClient.swift`
- `LxMusic/Core/SourceEngine/`：`SourceModels.swift`、`SourceRuntime.swift`、`ScriptStore.swift`
- `LxMusic/Core/Player/`：`PlayerEngine.swift`、`NowPlayingController.swift`
- `LxMusic/Models/`：`MusicInfo.swift`
- `LxMusic/Features/Library/`：`LibraryView.swift`、`LibraryViewModel.swift`
- `LxMusic/Features/Player/`：`MiniPlayerView.swift`
- `LxMusic/Features/Settings/`：`SettingsView.swift`、`DocumentPicker.swift`
- `LxMusic/Resources/`：`user-api-preload.js`、`default-source.js`、`sample_songs.json`
- `LxMusicTests/`：各模块单元测试

---

### Task 1: 工程脚手架与空壳

**Files:**
- Create: `.gitignore`
- Create: `project.yml`
- Create: `LxMusic/App/LxMusicApp.swift`
- Create: `LxMusic/App/AppContainer.swift`
- Create: `LxMusic/App/RootView.swift`
- Create: `LxMusicTests/SmokeTests.swift`

- [x] **Step 1: 创建 .gitignore**

```gitignore
.DS_Store
build/
DerivedData/
xcuserdata/
*.xcuserstate
*.ipa
```

- [x] **Step 2: 创建 project.yml**

```yaml
name: LxMusic
options:
  bundleIdPrefix: com.hopedeng
  deploymentTarget:
    iOS: "15.0"
  createIntermediateGroups: true
settings:
  base:
    SWIFT_VERSION: "5.9"
    IPHONEOS_DEPLOYMENT_TARGET: "15.0"
targets:
  LxMusic:
    type: application
    platform: iOS
    sources:
      - path: LxMusic
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.hopedeng.lxmusic
        PRODUCT_NAME: LxMusic
        TARGETED_DEVICE_FAMILY: "1"
    info:
      path: LxMusic/Info.plist
      properties:
        CFBundleDisplayName: LxMusic
        CFBundleShortVersionString: "0.1.0"
        CFBundleVersion: "1"
        UILaunchScreen: {}
        UIBackgroundModes:
          - audio
        UISupportedInterfaceOrientations:
          - UIInterfaceOrientationPortrait
  LxMusicTests:
    type: bundle.unit-test
    platform: iOS
    sources:
      - path: LxMusicTests
    dependencies:
      - target: LxMusic
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.hopedeng.lxmusic.tests
        GENERATE_INFOPLIST_FILE: YES
```

- [x] **Step 3: 创建应用入口与空壳**

`LxMusic/App/LxMusicApp.swift`：

```swift
import SwiftUI

@main
struct LxMusicApp: App {
  @StateObject private var container = AppContainer()

  var body: some Scene {
    WindowGroup {
      RootView(container: container)
    }
  }
}
```

`LxMusic/App/AppContainer.swift`：

```swift
import Foundation

@MainActor
final class AppContainer: ObservableObject {
}
```

`LxMusic/App/RootView.swift`：

```swift
import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer

  var body: some View {
    NavigationView {
      Text("LxMusic")
        .navigationTitle("歌单")
    }
  }
}
```

- [x] **Step 4: 创建冒烟测试**

`LxMusicTests/SmokeTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class SmokeTests: XCTestCase {
  func testAppContainerCanBeCreated() {
    _ = AppContainer()
  }
}
```

- [x] **Step 5: 生成工程并构建**

Run:
```bash
xcodegen generate
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Expected: `** BUILD SUCCEEDED **`，且生成 `LxMusic.xcodeproj`。

- [x] **Step 6: 运行测试**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected: `** TEST SUCCEEDED **`。

- [x] **Step 7: 提交**

```bash
git add .gitignore project.yml LxMusic LxMusicTests LxMusic.xcodeproj
git commit -m "chore: scaffold native iOS app"
```

> **实现记录（偏差）：** 为使 Xcode 16.4 下 `xcodebuild test` 通过，额外需要：
> - 顶层 `settings.configs.Debug` 设置 `ENABLE_TESTABILITY: YES`、`SWIFT_OPTIMIZATION_LEVEL: "-Onone"`；
> - 测试 target 显式设置 `PRODUCT_NAME: LxMusicTests`（否则生成 `.xctest`）与 `BUNDLE_LOADER: "$(TEST_HOST)"`；
> - 顶层 `settings.base` 增加 `ALWAYS_SEARCH_USER_PATHS: NO` 以消除 headermap 警告；
> - 冒烟测试方法标注 `@MainActor`（`AppContainer` 是 `@MainActor`）。

---

### Task 2: CryptoPrimitives（Base64 / MD5 / 有符号字节）

**Files:**
- Create: `LxMusic/Core/Crypto/CryptoPrimitives.swift`
- Test: `LxMusicTests/CryptoPrimitivesTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/CryptoPrimitivesTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class CryptoPrimitivesTests: XCTestCase {
  func testBase64Encode() {
    XCTAssertEqual(CryptoPrimitives.base64Encode("hello"), "aGVsbG8=")
  }

  func testBase64Decode() {
    XCTAssertEqual(CryptoPrimitives.base64Decode("aGVsbG8="), Data("hello".utf8))
  }

  func testMD5DecodesURLEncodedInput() {
    XCTAssertEqual(CryptoPrimitives.md5Hex(urlEncoded: "hello"), "5d41402abc4b2a76b9719d911017c592")
  }

  func testMD5TreatsPlusAsSpace() {
    XCTAssertEqual(
      CryptoPrimitives.md5Hex(urlEncoded: "a+b"),
      CryptoPrimitives.md5Hex(urlEncoded: "a%20b")
    )
  }

  func testSignedByteArrayUsesSignedValues() {
    XCTAssertEqual(CryptoPrimitives.signedByteArrayJSON(base64: "/wCA"), "[-1,0,-128]")
  }
}
```

- [x] **Step 2: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/CryptoPrimitivesTests
```

Expected: 编译失败，提示 `CryptoPrimitives` 不存在。

- [x] **Step 3: 实现**

`LxMusic/Core/Crypto/CryptoPrimitives.swift`：

```swift
import CryptoKit
import Foundation

enum CryptoPrimitives {
  static func base64Encode(_ string: String) -> String {
    Data(string.utf8).base64EncodedString()
  }

  static func base64Decode(_ string: String) -> Data? {
    Data(base64Encoded: string, options: .ignoreUnknownCharacters)
  }

  static func md5Hex(urlEncoded string: String) -> String {
    let percentDecoded = string.removingPercentEncoding ?? string
    let decoded = percentDecoded.replacingOccurrences(of: "+", with: " ")
    let digest = Insecure.MD5.hash(data: Data(decoded.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  /// 对齐 Android 的 `b642buf`：Base64 解码后按有符号 Int8 输出 JSON 数组。
  static func signedByteArrayJSON(base64 string: String) -> String {
    guard let data = base64Decode(string) else { return "" }
    let values = data.map { String(Int8(bitPattern: $0)) }
    return "[" + values.joined(separator: ",") + "]"
  }
}
```

- [x] **Step 4: 运行测试确认通过**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/CryptoPrimitivesTests
```

Expected: 全部通过。

- [x] **Step 5: 提交**

```bash
git add LxMusic/Core/Crypto/CryptoPrimitives.swift LxMusicTests/CryptoPrimitivesTests.swift
git commit -m "feat: add base64/md5/signed-byte crypto primitives"
```

---

### Task 3: AESCipher（CBC-PKCS7 / ECB-NoPadding）

**Files:**
- Create: `LxMusic/Core/Crypto/AESCipher.swift`
- Test: `LxMusicTests/AESCipherTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/AESCipherTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class AESCipherTests: XCTestCase {
  private let keyB64 = CryptoPrimitives.base64Encode("0123456789abcdef")

  func testECBNoPaddingMatchesOpenSSL() {
    let dataB64 = CryptoPrimitives.base64Encode("abcdefghijklmnop")
    let result = AESCipher.encrypt(
      dataB64: dataB64,
      keyB64: keyB64,
      ivB64: "",
      modeString: "AES"
    )
    XCTAssertEqual(result, "hWJ98EUed0DrJgsd8fT8ZA==")
  }

  func testCBCPKCS7MatchesOpenSSL() {
    let dataB64 = CryptoPrimitives.base64Encode("hello world")
    let ivB64 = CryptoPrimitives.base64Encode(Data([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]))
    let result = AESCipher.encrypt(
      dataB64: dataB64,
      keyB64: keyB64,
      ivB64: ivB64,
      modeString: "AES/CBC/PKCS7Padding"
    )
    XCTAssertEqual(result, "OQaYvr78d5eogNH32Thzqw==")
  }

  func testEmptyIVSelectsECB() {
    let dataB64 = CryptoPrimitives.base64Encode("abcdefghijklmnop")
    XCTAssertEqual(
      AESCipher.encrypt(dataB64: dataB64, keyB64: keyB64, ivB64: "", modeString: "AES/CBC/PKCS7Padding"),
      AESCipher.encrypt(dataB64: dataB64, keyB64: keyB64, ivB64: "", modeString: "AES")
    )
  }
}
```

- [x] **Step 2: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/AESCipherTests
```

Expected: 编译失败，提示 `AESCipher` 不存在。

- [x] **Step 3: 实现**

`LxMusic/Core/Crypto/AESCipher.swift`：

```swift
import CommonCrypto
import Foundation

enum AESCipher {
  enum Mode {
    case cbcPKCS7
    case ecbNoPadding
  }

  static func encrypt(dataB64: String, keyB64: String, ivB64: String, modeString: String) -> String {
    guard let data = CryptoPrimitives.base64Decode(dataB64),
          let key = CryptoPrimitives.base64Decode(keyB64) else {
      return ""
    }
    let iv = ivB64.isEmpty ? Data() : (CryptoPrimitives.base64Decode(ivB64) ?? Data())
    let mode: Mode = iv.isEmpty ? .ecbNoPadding : .cbcPKCS7
    return encrypt(data: data, key: key, iv: iv, mode: mode)?.base64EncodedString() ?? ""
  }

  static func encrypt(data: Data, key: Data, iv: Data, mode: Mode) -> Data? {
    var ivBytes = [UInt8](repeating: 0, count: 16)
    if mode == .cbcPKCS7 {
      let prefix = [UInt8](iv.prefix(16))
      for (index, byte) in prefix.enumerated() {
        ivBytes[index] = byte
      }
    }

    let options = mode == .cbcPKCS7 ? CCOptions(kCCOptionPKCS7Padding) : 0
    var output = [UInt8](repeating: 0, count: data.count + kCCBlockSizeAES128)
    var outputLength = 0
    let status = CCCrypt(
      CCOperation(kCCEncrypt),
      CCAlgorithm(kCCAlgorithmAES),
      options,
      [UInt8](key), key.count,
      mode == .cbcPKCS7 ? ivBytes : nil,
      [UInt8](data), data.count,
      &output, output.count,
      &outputLength
    )
    guard status == kCCSuccess else { return nil }
    return Data(output.prefix(outputLength))
  }
}
```

- [x] **Step 4: 运行测试确认通过**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/AESCipherTests
```

Expected: 全部通过。

- [x] **Step 5: 提交**

```bash
git add LxMusic/Core/Crypto/AESCipher.swift LxMusicTests/AESCipherTests.swift
git commit -m "feat: add AES CBC/ECB host encryption"
```

---

### Task 4: RSACipher（X.509 公钥 + NoPadding）

**Files:**
- Create: `LxMusic/Core/Crypto/RSACipher.swift`
- Test: `LxMusicTests/RSACipherTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/RSACipherTests.swift`：

```swift
import Security
import XCTest
@testable import LxMusic

final class RSACipherTests: XCTestCase {
  func testNoPaddingEncryptRoundTrip() throws {
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
      kSecAttrKeySizeInBits as String: 2048,
    ]
    var error: Unmanaged<CFError>?
    let privateKey = try XCTUnwrap(SecKeyCreateRandomKey(attributes as CFDictionary, &error))
    let publicKey = try XCTUnwrap(SecKeyCopyPublicKey(privateKey))
    let pkcs1 = try XCTUnwrap(SecKeyCopyExternalRepresentation(publicKey, &error) as Data?)
    let spki = RSACipher.spki(fromPKCS1: pkcs1)

    var plaintext = Data(count: 256)
    for index in 0..<plaintext.count {
      plaintext[index] = UInt8(index % 256)
    }

    let encryptedB64 = RSACipher.encrypt(
      dataB64: plaintext.base64EncodedString(),
      publicKeyBase64DER: spki.base64EncodedString(),
      padding: "RSA/ECB/NoPadding"
    )
    let encrypted = try XCTUnwrap(Data(base64Encoded: encryptedB64))
    let decrypted = try XCTUnwrap(
      SecKeyCreateDecryptedData(privateKey, .rsaEncryptionRaw, encrypted as CFData, &error) as Data?
    )
    XCTAssertEqual(decrypted, plaintext)
  }

  func testInvalidKeyReturnsEmptyString() {
    XCTAssertEqual(
      RSACipher.encrypt(dataB64: "aGVsbG8=", publicKeyBase64DER: "aGVsbG8=", padding: "RSA/ECB/NoPadding"),
      ""
    )
  }
}
```

- [x] **Step 2: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/RSACipherTests
```

Expected: 编译失败，提示 `RSACipher` 不存在。

- [x] **Step 3: 实现**

`LxMusic/Core/Crypto/RSACipher.swift`：

```swift
import Foundation
import Security

enum RSACipher {
  static func encrypt(dataB64: String, publicKeyBase64DER: String, padding: String) -> String {
    guard let data = CryptoPrimitives.base64Decode(dataB64),
          let spki = CryptoPrimitives.base64Decode(publicKeyBase64DER),
          let pkcs1 = pkcs1PublicKey(fromSPKI: spki),
          let key = SecKeyCreateWithData(
            pkcs1 as CFData,
            [
              kSecAttrKeyType: kSecAttrKeyTypeRSA,
              kSecAttrKeyClass: kSecAttrKeyClassPublic,
            ] as CFDictionary,
            nil
          ) else {
      return ""
    }

    let algorithm: SecKeyAlgorithm = padding.contains("OAEPWithSHA1AndMGF1Padding")
      ? .rsaEncryptionOAEPSHA1
      : .rsaEncryptionRaw
    guard SecKeyIsAlgorithmSupported(key, .encrypt, algorithm),
          let encrypted = SecKeyCreateEncryptedData(key, algorithm, data as CFData, nil) else {
      return ""
    }
    return (encrypted as Data).base64EncodedString()
  }

  /// 从 SubjectPublicKeyInfo（X.509）中提取 PKCS#1 RSAPublicKey。
  static func pkcs1PublicKey(fromSPKI spki: Data) -> Data? {
    guard let tagRange = spki.range(of: Data([0x03])), tagRange.lowerBound > 0 else { return nil }
    var index = tagRange.upperBound
    guard index < spki.count else { return nil }
    var length = Int(spki[index])
    index += 1
    if length & 0x80 != 0 {
      let byteCount = length & 0x7f
      guard byteCount > 0, index + byteCount <= spki.count else { return nil }
      length = 0
      for offset in 0..<byteCount {
        length = (length << 8) | Int(spki[index + offset])
      }
      index += byteCount
    }
    guard length > 1, index + length <= spki.count else { return nil }
    let start = index + 1
    return spki.subdata(in: start..<(start + length - 1))
  }

  /// 把 PKCS#1 RSAPublicKey 包装成 SubjectPublicKeyInfo。
  static func spki(fromPKCS1 pkcs1: Data) -> Data {
    let algorithm = Data([
      0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86,
      0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00,
    ])
    let bitString = Data([0x00]) + pkcs1
    let bitStringContent = Data([0x03]) + derLength(bitString.count) + bitString
    let content = algorithm + bitStringContent
    return Data([0x30]) + derLength(content.count) + content
  }

  private static func derLength(_ length: Int) -> Data {
    if length < 0x80 { return Data([UInt8(length)]) }
    var value = length
    var bytes: [UInt8] = []
    while value > 0 {
      bytes.insert(UInt8(value & 0xff), at: 0)
      value >>= 8
    }
    return Data([0x80 | UInt8(bytes.count)] + bytes)
  }
}
```

- [x] **Step 4: 运行测试确认通过**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/RSACipherTests
```

Expected: 全部通过。

- [x] **Step 5: 提交**

```bash
git add LxMusic/Core/Crypto/RSACipher.swift LxMusicTests/RSACipherTests.swift
git commit -m "feat: add RSA host encryption"
```

---

### Task 5: HTTPClient

**Files:**
- Create: `LxMusic/Core/Network/HTTPClient.swift`
- Test: `LxMusicTests/HTTPClientTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/HTTPClientTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class HTTPClientTests: XCTestCase {
  override func tearDown() {
    MockURLProtocol.handler = nil
    super.tearDown()
  }

  private func makeClient() -> HTTPClient {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockURLProtocol.self]
    return HTTPClient(session: URLSession(configuration: configuration))
  }

  func testGETUsesDefaultUserAgent() {
    MockURLProtocol.handler = { request in
      XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), HTTPClient.defaultUserAgent)
      let response = HTTPURLResponse(
        url: request.url!,
        statusCode: 200,
        httpVersion: nil,
        headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data("{\"code\":0}".utf8))
    }

    let expectation = expectation(description: "response")
    makeClient().request(url: "https://example.com/api", options: [:]) { result in
      switch result {
      case .success(let response):
        XCTAssertEqual(response.statusCode, 200)
        XCTAssertEqual(response.body, "{\"code\":0}")
        XCTAssertFalse(response.isBinary)
      case .failure(let error):
        XCTFail("\(error)")
      }
      expectation.fulfill()
    }
    wait(for: [expectation], timeout: 2)
  }

  func testFormBodyIsURLEncoded() {
    MockURLProtocol.handler = { request in
      let body = request.httpBody.flatMap { String(data: $0, encoding: .utf8) }
      XCTAssertEqual(body, "a=1&b=x%20y")
      XCTAssertEqual(
        request.value(forHTTPHeaderField: "Content-Type"),
        "application/x-www-form-urlencoded"
      )
      let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (response, Data())
    }

    let expectation = expectation(description: "response")
    let options: [String: Any] = [
      "method": "post",
      "form": ["a": "1", "b": "x y"],
    ]
    makeClient().request(url: "https://example.com/api", options: options) { _ in
      expectation.fulfill()
    }
    wait(for: [expectation], timeout: 2)
  }

  func testBinaryBodyIsBase64Encoded() {
    MockURLProtocol.handler = { request in
      let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (response, Data([0x00, 0xff]))
    }

    let expectation = expectation(description: "response")
    makeClient().request(url: "https://example.com/api", options: ["binary": true]) { result in
      if case .success(let response) = result {
        XCTAssertTrue(response.isBinary)
        XCTAssertEqual(response.body, "AP8=")
      } else {
        XCTFail("unexpected failure")
      }
      expectation.fulfill()
    }
    wait(for: [expectation], timeout: 2)
  }
}

final class MockURLProtocol: URLProtocol {
  static var handler: ((URLRequest) -> (HTTPURLResponse, Data))?

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let handler = Self.handler else { return }
    let (response, data) = handler(request)
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: data)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
```

- [x] **Step 2: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/HTTPClientTests
```

Expected: 编译失败，提示 `HTTPClient` 不存在。

- [x] **Step 3: 实现**

`LxMusic/Core/Network/HTTPClient.swift`：

```swift
import Foundation

struct HTTPResponse {
  let statusCode: Int
  let statusMessage: String
  let headers: [String: String]
  let body: String
  let isBinary: Bool
}

final class HTTPClient {
  static let defaultUserAgent = "Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/69.0.3497.100 Safari/537.36"

  private let session: URLSession

  init(session: URLSession = .shared) {
    self.session = session
  }

  @discardableResult
  func request(
    url: String,
    options: [String: Any],
    completion: @escaping (Result<HTTPResponse, Error>) -> Void
  ) -> () -> Void {
    guard let url = URL(string: url) else {
      completion(.failure(URLError(.badURL)))
      return {}
    }

    var request = URLRequest(url: url)
    request.httpMethod = (options["method"] as? String ?? "get").uppercased()
    if let timeout = options["timeout"] as? Double, timeout > 0 {
      request.timeoutInterval = timeout / 1000
    }

    var headers = options["headers"] as? [String: String] ?? [:]
    if headers["User-Agent"] == nil {
      headers["User-Agent"] = Self.defaultUserAgent
    }

    if let form = options["form"] as? [String: Any] {
      headers["Content-Type"] = headers["Content-Type"] ?? "application/x-www-form-urlencoded"
      let encoded = form
        .map { "\(Self.percentEncode($0.key))=\(Self.percentEncode(String(describing: $0.value)))" }
        .joined(separator: "&")
      request.httpBody = encoded.data(using: .utf8)
    } else if let formData = options["formData"] as? String {
      request.httpBody = formData.data(using: .utf8)
    } else if let body = options["body"] {
      if let string = body as? String {
        request.httpBody = string.data(using: .utf8)
      } else if JSONSerialization.isValidJSONObject(body),
                let data = try? JSONSerialization.data(withJSONObject: body) {
        request.httpBody = data
        headers["Content-Type"] = headers["Content-Type"] ?? "application/json"
      }
    }

    request.allHTTPHeaderFields = headers
    let binary = options["binary"] as? Bool ?? false

    let task = session.dataTask(with: request) { data, response, error in
      if let error = error {
        completion(.failure(error))
        return
      }
      guard let http = response as? HTTPURLResponse else {
        completion(.failure(URLError(.badServerResponse)))
        return
      }
      let body: String
      if binary {
        body = (data ?? Data()).base64EncodedString()
      } else {
        body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
      }
      let headerFields = http.allHeaderFields.reduce(into: [String: String]()) { result, pair in
        guard let key = pair.key as? String else { return }
        result[key] = String(describing: pair.value)
      }
      completion(.success(HTTPResponse(
        statusCode: http.statusCode,
        statusMessage: HTTPURLResponse.localizedString(forStatusCode: http.statusCode),
        headers: headerFields,
        body: body,
        isBinary: binary
      )))
    }
    task.resume()
    return { task.cancel() }
  }

  private static func percentEncode(_ value: String) -> String {
    value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? value
  }
}
```

- [x] **Step 4: 运行测试确认通过**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/HTTPClientTests
```

Expected: 全部通过。

- [x] **Step 5: 提交**

```bash
git add LxMusic/Core/Network/HTTPClient.swift LxMusicTests/HTTPClientTests.swift
git commit -m "feat: add URLSession based HTTP client"
```

---

### Task 6: SourceModels 与 preload 资源

**Files:**
- Create: `LxMusic/Core/SourceEngine/SourceModels.swift`
- Create: `LxMusic/Resources/user-api-preload.js`
- Create: `LxMusic/Models/MusicInfo.swift`
- Test: `LxMusicTests/SourceModelsTests.swift`

- [x] **Step 1: 复制 preload 脚本**

Run:
```bash
mkdir -p LxMusic/Resources
cp /Users/hope_deng/works/mine/lx-music/lx-music-mobile/android/app/src/main/assets/script/user-api-preload.js LxMusic/Resources/user-api-preload.js
```

Expected: `LxMusic/Resources/user-api-preload.js` 存在且非空。

- [x] **Step 2: 写失败测试**

`LxMusicTests/SourceModelsTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class SourceModelsTests: XCTestCase {
  func testDecodesInitInfo() throws {
    let json = """
    {"sources":{"kw":{"type":"music","actions":["musicUrl"],"qualitys":["128k"]}}}
    """
    let info = try JSONDecoder().decode(InitInfo.self, from: Data(json.utf8))
    XCTAssertEqual(info.sources["kw"]?.qualitys, ["128k"])
  }

  func testMusicInfoJSONObjectContainsMeta() throws {
    let json = """
    {
      "id": "1",
      "name": "song",
      "singer": "artist",
      "source": "kw",
      "interval": "03:00",
      "meta": {"songmid": "abc", "hash": "def"}
    }
    """
    let music = try JSONDecoder().decode(MusicInfo.self, from: Data(json.utf8))
    let object = music.jsonObject
    XCTAssertEqual(object["name"] as? String, "song")
    let meta = object["meta"] as? [String: Any]
    XCTAssertEqual(meta?["hash"] as? String, "def")
  }
}
```

- [x] **Step 3: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/SourceModelsTests
```

Expected: 编译失败，提示 `InitInfo` / `MusicInfo` 不存在。

- [x] **Step 4: 实现 SourceModels**

`LxMusic/Core/SourceEngine/SourceModels.swift`：

```swift
import Foundation

struct InitInfo: Decodable, Equatable {
  struct Source: Decodable, Equatable {
    let type: String
    let actions: [String]
    let qualitys: [String]
  }

  let sources: [String: Source]
}

enum SourceRuntimeError: LocalizedError, Equatable {
  case preloadMissing
  case scriptLoadFailed(String)
  case initFailed(String)
  case requestTimeout
  case requestFailed(String)
  case invalidResponse

  var errorDescription: String? {
    switch self {
    case .preloadMissing:
      return "缺少音源预加载脚本"
    case .scriptLoadFailed(let message):
      return "音源脚本加载失败：\(message)"
    case .initFailed(let message):
      return "音源脚本初始化失败：\(message)"
    case .requestTimeout:
      return "音源请求超时"
    case .requestFailed(let message):
      return "音源请求失败：\(message)"
    case .invalidResponse:
      return "音源返回数据无效"
    }
  }
}
```

- [x] **Step 5: 实现 MusicInfo**

`LxMusic/Models/MusicInfo.swift`：

```swift
import Foundation

struct MusicInfo: Codable, Equatable, Identifiable {
  let id: String
  let name: String
  let singer: String
  let source: String
  let interval: String?
  let meta: [String: JSONValue]

  var jsonObject: [String: Any] {
    var object: [String: Any] = [
      "id": id,
      "name": name,
      "singer": singer,
      "source": source,
    ]
    if let interval = interval {
      object["interval"] = interval
    }
    object["meta"] = meta.mapValues { $0.anyValue }
    return object
  }
}

enum JSONValue: Codable, Equatable {
  case string(String)
  case number(Double)
  case bool(Bool)
  case null

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else {
      self = .null
    }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let value):
      try container.encode(value)
    case .number(let value):
      try container.encode(value)
    case .bool(let value):
      try container.encode(value)
    case .null:
      try container.encodeNil()
    }
  }

  var anyValue: Any {
    switch self {
    case .string(let value):
      return value
    case .number(let value):
      return value
    case .bool(let value):
      return value
    case .null:
      return NSNull()
    }
  }
}
```

- [x] **Step 6: 重新生成工程（新增资源）并运行测试**

Run:
```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/SourceModelsTests
```

Expected: 全部通过。

- [x] **Step 7: 提交**

```bash
git add LxMusic/Core/SourceEngine/SourceModels.swift LxMusic/Models/MusicInfo.swift LxMusic/Resources/user-api-preload.js LxMusicTests/SourceModelsTests.swift LxMusic.xcodeproj
git commit -m "feat: add source models and preload resource"
```

---

### Task 7: SourceRuntime 加载与 init 事件

**Files:**
- Create: `LxMusic/Core/SourceEngine/SourceRuntime.swift`
- Create: `LxMusic/Core/SourceEngine/ScriptStore.swift`（仅 `ScriptMeta` 类型，完整存储在 Task 9）
- Test: `LxMusicTests/SourceRuntimeTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/SourceRuntimeTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class SourceRuntimeTests: XCTestCase {
  private var preload: String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/user-api-preload.js")
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  private var meta: ScriptMeta {
    ScriptMeta(
      id: "test",
      name: "Test Source",
      description: "",
      version: "1.0.0",
      author: "",
      homepage: "",
      fileName: "test.js"
    )
  }

  func testLoadsScriptAndReceivesInit() async throws {
    let script = """
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, () => 'https://example.com/audio.mp3')
    send(EVENT_NAMES.inited, {
      sources: {
        kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] }
      }
    })
    """
    let runtime = SourceRuntime()
    let info = try await runtime.load(script: script, meta: meta, preload: preload)
    XCTAssertEqual(info.sources["kw"]?.actions, ["musicUrl"])
    XCTAssertEqual(info.sources["kw"]?.qualitys, ["128k"])
  }

  func testInvalidScriptFails() async {
    let runtime = SourceRuntime()
    do {
      _ = try await runtime.load(script: "this is not javascript {{{", meta: meta, preload: preload)
      XCTFail("expected failure")
    } catch {
      XCTAssertTrue(error is SourceRuntimeError)
    }
  }

  func testMissingPreloadFails() async {
    let runtime = SourceRuntime()
    do {
      _ = try await runtime.load(script: "", meta: meta, preload: "")
      XCTFail("expected failure")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .preloadMissing)
    }
  }
}
```

- [x] **Step 2: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/SourceRuntimeTests
```

Expected: 编译失败，提示 `SourceRuntime` / `ScriptMeta` 不存在。

- [x] **Step 3: 定义 ScriptMeta**

`LxMusic/Core/SourceEngine/ScriptStore.swift`（此任务只放类型，Task 9 补实现）：

```swift
import Foundation

struct ScriptMeta: Codable, Equatable {
  let id: String
  let name: String
  let description: String
  let version: String
  let author: String
  let homepage: String
  let fileName: String
}
```

- [x] **Step 4: 实现 SourceRuntime（加载 + init + 宿主函数）**

`LxMusic/Core/SourceEngine/SourceRuntime.swift`：

```swift
import Foundation
import JavaScriptCore

final class SourceRuntime {
  private let queue = DispatchQueue(label: "com.hopedeng.lxmusic.source-runtime")
  private let http: HTTPClient
  private let requestTimeout: TimeInterval
  private let initTimeout: TimeInterval
  private var context: JSContext?
  private var key = UUID().uuidString
  private var initContinuation: CheckedContinuation<InitInfo, Error>?
  private var pending: [String: CheckedContinuation<URL, Error>] = [:]
  private var timeoutWorkItems: [String: DispatchWorkItem] = [:]
  private var isReady = false

  init(
    http: HTTPClient = HTTPClient(),
    requestTimeout: TimeInterval = 20,
    initTimeout: TimeInterval = 10
  ) {
    self.http = http
    self.requestTimeout = requestTimeout
    self.initTimeout = initTimeout
  }

  func load(script: String, meta: ScriptMeta, preload: String) async throws -> InitInfo {
    try await withCheckedThrowingContinuation { continuation in
      queue.async {
        do {
          try self.prepare(preload: preload)
        } catch {
          continuation.resume(throwing: error)
          return
        }
        self.initContinuation = continuation
        self.context?.objectForKeyedSubscript("lx_setup")?.call(withArguments: [
          self.key,
          meta.id,
          meta.name,
          meta.description,
          meta.version,
          meta.author,
          meta.homepage,
          script,
        ])
        self.context?.evaluateScript(script)
        if let exception = self.context?.exception {
          self.context?.exception = nil
          self.finishInit(.failure(SourceRuntimeError.scriptLoadFailed(exception.toString() ?? "unknown")))
          return
        }
        self.queue.asyncAfter(deadline: .now() + self.initTimeout) {
          self.finishInit(.failure(SourceRuntimeError.initFailed("timeout")))
        }
      }
    }
  }

  func musicURL(source: String, musicInfo: MusicInfo, quality: String) async throws -> URL {
    let requestKey = "request__\(UUID().uuidString)"
    let payload: [String: Any] = [
      "requestKey": requestKey,
      "data": [
        "source": source,
        "action": "musicUrl",
        "info": [
          "type": quality,
          "musicInfo": musicInfo.jsonObject,
        ],
      ],
    ]
    guard let data = try? JSONSerialization.data(withJSONObject: payload),
          let json = String(data: data, encoding: .utf8) else {
      throw SourceRuntimeError.invalidResponse
    }

    return try await withCheckedThrowingContinuation { continuation in
      queue.async {
        guard self.isReady else {
          continuation.resume(throwing: SourceRuntimeError.initFailed("script not ready"))
          return
        }
        self.pending[requestKey] = continuation
        let work = DispatchWorkItem { [weak self] in
          self?.finishRequest(requestKey, .failure(SourceRuntimeError.requestTimeout))
        }
        self.timeoutWorkItems[requestKey] = work
        self.queue.asyncAfter(deadline: .now() + self.requestTimeout, execute: work)
        self.callJS(action: "request", data: json)
      }
    }
  }

  private func prepare(preload: String) throws {
    guard !preload.isEmpty, let context = JSContext() else {
      throw SourceRuntimeError.preloadMissing
    }
    self.context = context
    self.key = UUID().uuidString
    self.isReady = false
    installNativeFunctions(in: context)
    context.evaluateScript(preload)
    if let exception = context.exception {
      context.exception = nil
      throw SourceRuntimeError.preloadMissing
    }
  }

  private func installNativeFunctions(in context: JSContext) {
    let nativeCall: @convention(block) (String, String, String) -> Void = { [weak self] key, action, data in
      guard let self = self, key == self.key else { return }
      self.handleNative(action: action, data: data)
    }
    context.setObject(nativeCall, forKeyedSubscript: "__lx_native_call__" as NSString)

    let setTimeout: @convention(block) (Double, Double) -> Void = { [weak self] id, timeout in
      guard let self = self else { return }
      self.queue.asyncAfter(deadline: .now() + timeout / 1000) {
        self.callJS(action: "__set_timeout__", data: nil, argument: id)
      }
    }
    context.setObject(setTimeout, forKeyedSubscript: "__lx_native_call__set_timeout" as NSString)

    let str2b64: @convention(block) (String) -> String = { CryptoPrimitives.base64Encode($0) }
    context.setObject(str2b64, forKeyedSubscript: "__lx_native_call__utils_str2b64" as NSString)

    let b642buf: @convention(block) (String) -> String = { CryptoPrimitives.signedByteArrayJSON(base64: $0) }
    context.setObject(b642buf, forKeyedSubscript: "__lx_native_call__utils_b642buf" as NSString)

    let str2md5: @convention(block) (String) -> String = { CryptoPrimitives.md5Hex(urlEncoded: $0) }
    context.setObject(str2md5, forKeyedSubscript: "__lx_native_call__utils_str2md5" as NSString)

    let aes: @convention(block) (String, String, String, String) -> String = { data, key, iv, mode in
      AESCipher.encrypt(dataB64: data, keyB64: key, ivB64: iv, modeString: mode)
    }
    context.setObject(aes, forKeyedSubscript: "__lx_native_call__utils_aes_encrypt" as NSString)

    let rsa: @convention(block) (String, String, String) -> String = { data, key, padding in
      RSACipher.encrypt(dataB64: data, publicKeyBase64DER: key, padding: padding)
    }
    context.setObject(rsa, forKeyedSubscript: "__lx_native_call__utils_rsa_encrypt" as NSString)
  }

  private func callJS(action: String, data: String?, argument: Double? = nil) {
    guard let context = context,
          let function = context.objectForKeyedSubscript("__lx_native__") else { return }
    var arguments: [Any] = [key, action]
    if let data = data {
      arguments.append(data)
    } else if let argument = argument {
      arguments.append(argument)
    }
    function.call(withArguments: arguments)
  }

  private func handleNative(action: String, data: String) {
    switch action {
    case "init":
      handleInit(data: data)
    case "request":
      handleRequest(data: data)
    case "response":
      handleResponse(data: data)
    default:
      break
    }
  }

  private func handleInit(data: String) {
    guard let continuation = initContinuation else { return }
    initContinuation = nil
    do {
      let object = try JSONSerialization.jsonObject(with: Data(data.utf8))
      guard let dictionary = object as? [String: Any] else {
        continuation.resume(throwing: SourceRuntimeError.initFailed("invalid init payload"))
        return
      }
      let status = dictionary["status"] as? Bool ?? false
      guard status, let info = dictionary["info"] else {
        continuation.resume(throwing: SourceRuntimeError.initFailed(dictionary["errorMessage"] as? String ?? "unknown"))
        return
      }
      let infoData = try JSONSerialization.data(withJSONObject: info)
      let initInfo = try JSONDecoder().decode(InitInfo.self, from: infoData)
      isReady = true
      continuation.resume(returning: initInfo)
    } catch {
      continuation.resume(throwing: SourceRuntimeError.initFailed(error.localizedDescription))
    }
  }

  private func finishInit(_ result: Result<InitInfo, Error>) {
    guard let continuation = initContinuation else { return }
    initContinuation = nil
    continuation.resume(with: result)
  }

  private func handleRequest(data: String) {
    guard let object = try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any],
          let requestKey = object["requestKey"] as? String,
          let url = object["url"] as? String else { return }
    let options = object["options"] as? [String: Any] ?? [:]
    http.request(url: url, options: options) { [weak self] result in
      guard let self = self else { return }
      self.queue.async {
        self.sendHTTPResult(result, requestKey: requestKey)
      }
    }
  }

  private func sendHTTPResult(_ result: Result<HTTPResponse, Error>, requestKey: String) {
    let payload: [String: Any]
    switch result {
    case .success(let response):
      var body: Any = response.body
      if !response.isBinary,
         let data = response.body.data(using: .utf8),
         let parsed = try? JSONSerialization.jsonObject(with: data) {
        body = parsed
      }
      payload = [
        "requestKey": requestKey,
        "error": NSNull(),
        "response": [
          "statusCode": response.statusCode,
          "statusMessage": response.statusMessage,
          "headers": response.headers,
          "body": body,
        ],
      ]
    case .failure(let error):
      payload = [
        "requestKey": requestKey,
        "error": error.localizedDescription,
        "response": NSNull(),
      ]
    }
    guard let data = try? JSONSerialization.data(withJSONObject: payload),
          let json = String(data: data, encoding: .utf8) else { return }
    callJS(action: "response", data: json)
  }

  private func handleResponse(data: String) {
    guard let object = try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any],
          let requestKey = object["requestKey"] as? String else { return }
    let status = object["status"] as? Bool ?? false
    guard status else {
      finishRequest(requestKey, .failure(SourceRuntimeError.requestFailed(object["errorMessage"] as? String ?? "unknown")))
      return
    }
    guard let result = object["result"] as? [String: Any],
          let payload = result["data"] as? [String: Any],
          let urlString = payload["url"] as? String,
          let url = URL(string: urlString) else {
      finishRequest(requestKey, .failure(SourceRuntimeError.invalidResponse))
      return
    }
    finishRequest(requestKey, .success(url))
  }

  private func finishRequest(_ requestKey: String, _ result: Result<URL, Error>) {
    guard let continuation = pending.removeValue(forKey: requestKey) else { return }
    timeoutWorkItems.removeValue(forKey: requestKey)?.cancel()
    continuation.resume(with: result)
  }
}
```

- [x] **Step 5: 运行测试确认通过**

Run:
```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/SourceRuntimeTests
```

Expected: 全部通过（`testLoadsScriptAndReceivesInit` 能拿到 `kw` 的能力）。

> **实现记录（偏差）：** 原生 `JSContext` 没有 `console`，preload 末尾会调用 `console.log`，因此 `prepare` 在加载 preload 前注入空的 `console` 对象。

- [x] **Step 6: 提交**

```bash
git add LxMusic/Core/SourceEngine/SourceRuntime.swift LxMusic/Core/SourceEngine/ScriptStore.swift LxMusicTests/SourceRuntimeTests.swift LxMusic.xcodeproj
git commit -m "feat: add JavaScriptCore source runtime"
```

---

### Task 8: SourceRuntime 的 HTTP 桥与 musicURL

**Files:**
- Modify: `LxMusicTests/SourceRuntimeTests.swift`

- [x] **Step 1: 追加失败测试**

在 `LxMusicTests/SourceRuntimeTests.swift` 中追加：

```swift
  func testMusicURLUsesScriptRequest() async throws {
    MockURLProtocol.handler = { request in
      let body = "{\"url\":\"https://cdn.example.com/song.mp3\"}"
      let response = HTTPURLResponse(
        url: request.url!,
        statusCode: 200,
        httpVersion: nil,
        headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data(body.utf8))
    }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockURLProtocol.self]
    let http = HTTPClient(session: URLSession(configuration: configuration))

    let script = """
    const { EVENT_NAMES, request, on, send } = globalThis.lx
    on(EVENT_NAMES.request, ({ source, action }) => {
      if (action !== 'musicUrl') throw new Error('unsupported action')
      return new Promise((resolve, reject) => {
        request('https://api.example.com/url', { method: 'get' }, (err, resp) => {
          if (err) return reject(err)
          resolve(resp.body.url)
        })
      })
    })
    send(EVENT_NAMES.inited, {
      sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } }
    })
    """

    let runtime = SourceRuntime(http: http, requestTimeout: 2, initTimeout: 2)
    _ = try await runtime.load(script: script, meta: meta, preload: preload)
    let music = MusicInfo(
      id: "1",
      name: "song",
      singer: "artist",
      source: "kw",
      interval: nil,
      meta: ["hash": .string("abc")]
    )
    let url = try await runtime.musicURL(source: "kw", musicInfo: music, quality: "128k")
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/song.mp3")
  }

  func testMusicURLTimesOut() async {
    MockURLProtocol.handler = { _ in
      let response = HTTPURLResponse(url: URL(string: "https://api.example.com")!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      return (response, Data("{}".utf8))
    }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockURLProtocol.self]
    let http = HTTPClient(session: URLSession(configuration: configuration))

    let script = """
    const { EVENT_NAMES, on, send } = globalThis.lx
    on(EVENT_NAMES.request, () => new Promise(() => {}))
    send(EVENT_NAMES.inited, {
      sources: { kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k'] } }
    })
    """

    let runtime = SourceRuntime(http: http, requestTimeout: 0.2, initTimeout: 2)
    _ = try? await runtime.load(script: script, meta: meta, preload: preload)
    let music = MusicInfo(id: "1", name: "song", singer: "artist", source: "kw", interval: nil, meta: [:])
    do {
      _ = try await runtime.musicURL(source: "kw", musicInfo: music, quality: "128k")
      XCTFail("expected timeout")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .requestTimeout)
    }
  }
```

- [x] **Step 2: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/SourceRuntimeTests/testMusicURLUsesScriptRequest
```

Expected: 在 Task 7 的实现下应通过；若失败，按第 3 步修正。

- [x] **Step 3: 修正实现（如需要）**

确认 `SourceRuntime.handleNative` 已处理 `"response"`，且 `musicURL` 使用 `request` action。当前 Task 7 代码已包含。无需改动。

- [x] **Step 4: 运行全部 SourceRuntime 测试**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/SourceRuntimeTests
```

Expected: 全部通过。

- [x] **Step 5: 提交**

```bash
git add LxMusicTests/SourceRuntimeTests.swift
git commit -m "test: cover source runtime request bridge and timeout"
```

---

### Task 9: ScriptStore（导入与持久化）

**Files:**
- Modify: `LxMusic/Core/SourceEngine/ScriptStore.swift`
- Test: `LxMusicTests/ScriptStoreTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/ScriptStoreTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class ScriptStoreTests: XCTestCase {
  private var directory: URL!

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: directory)
  }

  func testInstallsBundledDefault() throws {
    let store = ScriptStore(directory: directory)
    let meta = try store.installBundledDefault("// @name 默认\n", name: "默认")
    XCTAssertEqual(meta.name, "默认")
    let loaded = try store.loadCurrentScript()
    XCTAssertEqual(loaded?.script, "// @name 默认\n")
  }

  func testImportsScriptAndParsesMeta() throws {
    let source = directory.appendingPathComponent("flower.js")
    let content = """
    /**
     * @name 野花
     * @description test
     * @version 1.0.0
     * @author someone
     */
    console.log('ok')
    """
    try content.write(to: source, atomically: true, encoding: .utf8)

    let store = ScriptStore(directory: directory.appendingPathComponent("store", isDirectory: true))
    let meta = try store.importScript(from: source)
    XCTAssertEqual(meta.name, "野花")
    XCTAssertEqual(meta.version, "1.0.0")
    let loaded = try store.loadCurrentScript()
    XCTAssertEqual(loaded?.meta.id, meta.id)
    XCTAssertTrue(loaded?.script.contains("console.log") == true)
  }
}
```

- [x] **Step 2: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/ScriptStoreTests
```

Expected: 编译失败，提示 `ScriptStore` 缺少初始化或方法。

- [x] **Step 3: 实现 ScriptStore**

把 `LxMusic/Core/SourceEngine/ScriptStore.swift` 替换为：

```swift
import Foundation

struct ScriptMeta: Codable, Equatable {
  let id: String
  let name: String
  let description: String
  let version: String
  let author: String
  let homepage: String
  let fileName: String
}

enum ScriptStoreError: LocalizedError {
  case tooLarge

  var errorDescription: String? {
    switch self {
    case .tooLarge:
      return "脚本文件过大"
    }
  }
}

final class ScriptStore {
  private let fileManager = FileManager.default
  private let directory: URL

  init(directory: URL? = nil) {
    let base = directory ?? fileManager
      .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("LxMusic/Sources", isDirectory: true)
    self.directory = base
    try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
  }

  var currentMeta: ScriptMeta? {
    guard let data = try? Data(contentsOf: metaURL),
          let meta = try? JSONDecoder().decode(ScriptMeta.self, from: data) else {
      return nil
    }
    return meta
  }

  func loadCurrentScript() throws -> (meta: ScriptMeta, script: String)? {
    guard let meta = currentMeta else { return nil }
    let script = try String(contentsOf: scriptURL(meta), encoding: .utf8)
    return (meta, script)
  }

  @discardableResult
  func importScript(from url: URL) throws -> ScriptMeta {
    let accessing = url.startAccessingSecurityScopedResource()
    defer {
      if accessing { url.stopAccessingSecurityScopedResource() }
    }
    let script = try String(contentsOf: url, encoding: .utf8)
    guard script.utf8.count <= 8 * 1024 * 1024 else {
      throw ScriptStoreError.tooLarge
    }
    let parsed = Self.parseMeta(script, fallback: url.deletingPathExtension().lastPathComponent)
    let id = UUID().uuidString
    let fileName = "\(id).js"
    try script.write(to: directory.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    let meta = ScriptMeta(
      id: id,
      name: parsed.name,
      description: parsed.description,
      version: parsed.version,
      author: parsed.author,
      homepage: parsed.homepage,
      fileName: fileName
    )
    try JSONEncoder().encode(meta).write(to: metaURL, options: .atomic)
    return meta
  }

  @discardableResult
  func installBundledDefault(_ script: String, name: String) throws -> ScriptMeta {
    let id = "bundled-default"
    let fileName = "\(id).js"
    try script.write(to: directory.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    let meta = ScriptMeta(
      id: id,
      name: name,
      description: "",
      version: "",
      author: "",
      homepage: "",
      fileName: fileName
    )
    try JSONEncoder().encode(meta).write(to: metaURL, options: .atomic)
    return meta
  }

  private var metaURL: URL {
    directory.appendingPathComponent("current.json")
  }

  private func scriptURL(_ meta: ScriptMeta) -> URL {
    directory.appendingPathComponent(meta.fileName)
  }

  private static func parseMeta(
    _ script: String,
    fallback: String
  ) -> (name: String, description: String, version: String, author: String, homepage: String) {
    func value(_ key: String) -> String? {
      let pattern = "@\(key)\\s+([^\\n\\r*]+)"
      guard let regex = try? NSRegularExpression(pattern: pattern),
            let match = regex.firstMatch(in: script, range: NSRange(script.startIndex..., in: script)),
            let range = Range(match.range(at: 1), in: script) else {
        return nil
      }
      return String(script[range]).trimmingCharacters(in: .whitespaces)
    }
    return (
      value("name") ?? fallback,
      value("description") ?? "",
      value("version") ?? "",
      value("author") ?? "",
      value("repository") ?? ""
    )
  }
}
```

- [x] **Step 4: 运行测试确认通过**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/ScriptStoreTests
```

Expected: 全部通过。

- [x] **Step 5: 提交**

```bash
git add LxMusic/Core/SourceEngine/ScriptStore.swift LxMusicTests/ScriptStoreTests.swift
git commit -m "feat: add script import and persistence"
```

---

### Task 10: PlayerEngine 与音频会话

**Files:**
- Create: `LxMusic/Core/Player/PlayerEngine.swift`
- Create: `LxMusic/Core/Player/NowPlayingController.swift`
- Test: `LxMusicTests/PlayerEngineTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/PlayerEngineTests.swift`：

```swift
import XCTest
@testable import LxMusic

@MainActor
final class PlayerEngineTests: XCTestCase {
  func testInitialStateIsStopped() {
    let engine = PlayerEngine()
    XCTAssertNil(engine.current)
    XCTAssertFalse(engine.state.isPlaying)
  }

  func testPlaySetsCurrentSong() {
    let engine = PlayerEngine()
    let music = MusicInfo(
      id: "1",
      name: "song",
      singer: "artist",
      source: "kw",
      interval: nil,
      meta: [:]
    )
    let url = URL(string: "https://example.com/audio.mp3")!
    engine.play(music, url: url)
    XCTAssertEqual(engine.current, music)
    XCTAssertTrue(engine.state.isPlaying)
    engine.pause()
    XCTAssertFalse(engine.state.isPlaying)
  }
}
```

- [x] **Step 2: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/PlayerEngineTests
```

Expected: 编译失败，提示 `PlayerEngine` 不存在。

- [x] **Step 3: 实现 NowPlayingController**

`LxMusic/Core/Player/NowPlayingController.swift`：

```swift
import Foundation
import MediaPlayer

@MainActor
final class NowPlayingController {
  var onPlay: (() -> Void)?
  var onPause: (() -> Void)?
  var onToggle: (() -> Void)?
  var onNext: (() -> Void)?
  var onPrevious: (() -> Void)?
  var onSeek: ((Double) -> Void)?

  private var title = ""
  private var artist = ""
  private var duration: Double = 0

  init() {
    registerCommands()
  }

  func update(title: String, artist: String, duration: Double) {
    self.title = title
    self.artist = artist
    self.duration = duration
    refresh(elapsed: 0)
  }

  func updateProgress(current: Double, duration: Double) {
    if duration > 0 { self.duration = duration }
    refresh(elapsed: current)
  }

  private func refresh(elapsed: Double) {
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: title,
      MPMediaItemPropertyArtist: artist,
      MPNowPlayingInfoPropertyPlaybackRate: 1.0,
    ]
    if duration > 0 {
      info[MPMediaItemPropertyPlaybackDuration] = duration
      info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
    }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  private func registerCommands() {
    let center = MPRemoteCommandCenter.shared()
    center.playCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onPlay?() }
      return .success
    }
    center.pauseCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onPause?() }
      return .success
    }
    center.togglePlayPauseCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onToggle?() }
      return .success
    }
    center.nextTrackCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onNext?() }
      return .success
    }
    center.previousTrackCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.onPrevious?() }
      return .success
    }
    center.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let position = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      Task { @MainActor in self?.onSeek?(position.positionTime) }
      return .success
    }
  }
}
```

- [x] **Step 4: 实现 PlayerEngine**

`LxMusic/Core/Player/PlayerEngine.swift`：

```swift
import AVFoundation
import Combine
import Foundation

struct PlaybackState {
  var isPlaying = false
  var currentTime: Double = 0
  var duration: Double = 0
}

@MainActor
final class PlayerEngine: NSObject, ObservableObject {
  @Published private(set) var state = PlaybackState()
  @Published private(set) var current: MusicInfo?
  @Published private(set) var errorMessage: String?

  var onNext: (() -> Void)?
  var onPrevious: (() -> Void)?

  private let player = AVPlayer()
  private let nowPlaying = NowPlayingController()
  private var timeObserver: Any?
  private var endObserver: NSObjectProtocol?

  override init() {
    super.init()
    configureAudioSession()
    nowPlaying.onPlay = { [weak self] in self?.play() }
    nowPlaying.onPause = { [weak self] in self?.pause() }
    nowPlaying.onToggle = { [weak self] in self?.toggle() }
    nowPlaying.onNext = { [weak self] in self?.onNext?() }
    nowPlaying.onPrevious = { [weak self] in self?.onPrevious?() }
    nowPlaying.onSeek = { [weak self] time in self?.seek(to: time) }
    observePlayer()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleInterruption(_:)),
      name: AVAudioSession.interruptionNotification,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleRouteChange(_:)),
      name: AVAudioSession.routeChangeNotification,
      object: nil
    )
  }

  deinit {
    if let timeObserver = timeObserver {
      player.removeTimeObserver(timeObserver)
    }
    if let endObserver = endObserver {
      NotificationCenter.default.removeObserver(endObserver)
    }
  }

  func play(_ music: MusicInfo, url: URL) {
    current = music
    errorMessage = nil
    let item = AVPlayerItem(url: url)
    player.replaceCurrentItem(with: item)
    player.play()
    state.isPlaying = true
    nowPlaying.update(title: music.name, artist: music.singer, duration: 0)
  }

  func play() {
    guard player.currentItem != nil else { return }
    player.play()
    state.isPlaying = true
  }

  func pause() {
    player.pause()
    state.isPlaying = false
  }

  func toggle() {
    state.isPlaying ? pause() : play()
  }

  func seek(to time: Double) {
    player.seek(to: CMTime(seconds: time, preferredTimescale: 600))
    state.currentTime = time
  }

  private func configureAudioSession() {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playback, mode: .default)
      try session.setActive(true)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  private func observePlayer() {
    timeObserver = player.addPeriodicTimeObserver(
      forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
      queue: .main
    ) { [weak self] time in
      guard let self = self else { return }
      self.state.currentTime = time.seconds
      if let duration = self.player.currentItem?.duration.seconds, duration.isFinite {
        self.state.duration = duration
      }
      self.nowPlaying.updateProgress(current: self.state.currentTime, duration: self.state.duration)
    }

    endObserver = NotificationCenter.default.addObserver(
      forName: .AVPlayerItemDidPlayToEndTime,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.onNext?()
    }
  }

  @objc private func handleInterruption(_ notification: Notification) {
    guard let info = notification.userInfo,
          let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
      return
    }
    if type == .began {
      pause()
    } else if let optionsValue = info[AVAudioSessionInterruptionOptionKey] as? UInt {
      let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
      if options.contains(.shouldResume) {
        play()
      }
    }
  }

  @objc private func handleRouteChange(_ notification: Notification) {
    guard let reasonValue = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
          let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
      return
    }
    if reason == .oldDeviceUnavailable {
      pause()
    }
  }
}
```

- [x] **Step 5: 运行测试确认通过**

Run:
```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/PlayerEngineTests
```

Expected: 全部通过。

- [x] **Step 6: 提交**

```bash
git add LxMusic/Core/Player LxMusicTests/PlayerEngineTests.swift LxMusic.xcodeproj
git commit -m "feat: add AVPlayer engine and now playing controls"
```

---

### Task 11: AppContainer 与歌单数据

**Files:**
- Create: `LxMusic/Resources/sample_songs.json`
- Create: `LxMusic/Resources/default-source.js`
- Modify: `LxMusic/App/AppContainer.swift`
- Test: `LxMusicTests/LibraryDataTests.swift`

- [x] **Step 1: 创建示例数据**

`LxMusic/Resources/sample_songs.json`（集成验证时把 `meta` 换成真实值）：

```json
[
  {
    "id": "sample-kw-1",
    "name": "示例歌曲",
    "singer": "示例歌手",
    "source": "kw",
    "interval": "03:30",
    "meta": { "songmid": "sample", "hash": "sample" }
  }
]
```

- [x] **Step 2: 复制默认音源脚本**

Run:
```bash
cp "/Users/hope_deng/works/mine/lx-music/source/source音源.js" LxMusic/Resources/default-source.js
```

Expected: `LxMusic/Resources/default-source.js` 存在且非空。

- [x] **Step 3: 写失败测试**

`LxMusicTests/LibraryDataTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class LibraryDataTests: XCTestCase {
  func testBundledSampleSongsCanBeDecoded() throws {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/sample_songs.json")
    let data = try Data(contentsOf: url)
    let songs = try JSONDecoder().decode([MusicInfo].self, from: data)
    XCTAssertFalse(songs.isEmpty)
    XCTAssertFalse(songs[0].source.isEmpty)
  }

  func testBundledDefaultScriptExists() throws {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/default-source.js")
    let script = try String(contentsOf: url, encoding: .utf8)
    XCTAssertTrue(script.contains("globalThis.lx"))
  }
}
```

- [x] **Step 4: 运行测试确认失败**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/LibraryDataTests
```

Expected: 测试文件找到资源后通过；若 `default-source.js` 缺失则失败。

- [x] **Step 5: 扩展 AppContainer**

`LxMusic/App/AppContainer.swift`：

```swift
import Foundation

@MainActor
final class AppContainer: ObservableObject {
  let scriptStore = ScriptStore()
  let player = PlayerEngine()
  let httpClient = HTTPClient()

  func loadSongs() -> [MusicInfo] {
    guard let url = Bundle.main.url(forResource: "sample_songs", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let songs = try? JSONDecoder().decode([MusicInfo].self, from: data) else {
      return []
    }
    return songs
  }

  func loadPreloadScript() -> String {
    guard let url = Bundle.main.url(forResource: "user-api-preload", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      return ""
    }
    return script
  }

  func loadBundledDefaultScript() -> String? {
    guard let url = Bundle.main.url(forResource: "default-source", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      return nil
    }
    return script
  }
}
```

- [x] **Step 6: 运行测试与构建**

Run:
```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LxMusicTests/LibraryDataTests
```

Expected: 全部通过。

- [x] **Step 7: 提交**

```bash
git add LxMusic/App/AppContainer.swift LxMusic/Resources/sample_songs.json LxMusic/Resources/default-source.js LxMusicTests/LibraryDataTests.swift LxMusic.xcodeproj
git commit -m "feat: add app container and bundled sample data"
```

---

### Task 12: LibraryViewModel 与歌单页

**Files:**
- Create: `LxMusic/Features/Library/LibraryViewModel.swift`
- Create: `LxMusic/Features/Library/LibraryView.swift`
- Modify: `LxMusic/App/RootView.swift`

- [x] **Step 1: 实现 LibraryViewModel**

`LxMusic/Features/Library/LibraryViewModel.swift`：

```swift
import Foundation

@MainActor
final class LibraryViewModel: ObservableObject {
  @Published private(set) var songs: [MusicInfo] = []
  @Published private(set) var loadingSongID: String?
  @Published var errorMessage: String?
  @Published private(set) var scriptName = "未加载"
  @Published private(set) var scriptError: String?
  @Published private(set) var initInfo: InitInfo?

  private let container: AppContainer
  private let preloadScript: String
  private var runtime: SourceRuntime?

  init(container: AppContainer) {
    self.container = container
    self.songs = container.loadSongs()
    self.preloadScript = container.loadPreloadScript()
    container.player.onNext = { [weak self] in self?.playNext() }
    container.player.onPrevious = { [weak self] in self?.playPrevious() }
  }

  func loadScript() async {
    do {
      let loaded: (meta: ScriptMeta, script: String)
      if let current = try container.scriptStore.loadCurrentScript() {
        loaded = current
      } else if let bundled = container.loadBundledDefaultScript() {
        let meta = try container.scriptStore.installBundledDefault(bundled, name: "内置音源")
        loaded = (meta, bundled)
      } else {
        throw SourceRuntimeError.preloadMissing
      }

      let runtime = SourceRuntime(http: container.httpClient)
      let info = try await runtime.load(
        script: loaded.script,
        meta: loaded.meta,
        preload: preloadScript
      )
      self.runtime = runtime
      self.initInfo = info
      self.scriptName = loaded.meta.name
      self.scriptError = nil
    } catch {
      self.runtime = nil
      self.initInfo = nil
      self.scriptName = "加载失败"
      self.scriptError = error.localizedDescription
    }
  }

  func play(_ song: MusicInfo) async {
    guard let runtime = runtime, let info = initInfo else {
      errorMessage = "请先加载音源脚本"
      return
    }
    guard let capability = info.sources[song.source] else {
      errorMessage = "当前音源不支持 \(song.source)"
      return
    }
    let quality = capability.qualitys.contains("128k")
      ? "128k"
      : (capability.qualitys.first ?? "128k")

    loadingSongID = song.id
    errorMessage = nil
    do {
      let url = try await runtime.musicURL(source: song.source, musicInfo: song, quality: quality)
      container.player.play(song, url: url)
    } catch {
      errorMessage = error.localizedDescription
    }
    loadingSongID = nil
  }

  func playNext() {
    guard let current = container.player.current,
          let index = songs.firstIndex(of: current) else { return }
    let next = songs[(index + 1) % songs.count]
    Task { await play(next) }
  }

  func playPrevious() {
    guard let current = container.player.current,
          let index = songs.firstIndex(of: current) else { return }
    let previous = songs[(index - 1 + songs.count) % songs.count]
    Task { await play(previous) }
  }
}
```

- [x] **Step 2: 实现 LibraryView**

`LxMusic/Features/Library/LibraryView.swift`：

```swift
import SwiftUI

struct LibraryView: View {
  @ObservedObject var viewModel: LibraryViewModel

  var body: some View {
    List(viewModel.songs) { song in
      Button {
        Task { await viewModel.play(song) }
      } label: {
        HStack {
          VStack(alignment: .leading, spacing: 4) {
            Text(song.name)
              .foregroundColor(.primary)
            Text(song.singer)
              .font(.caption)
              .foregroundColor(.secondary)
          }
          Spacer()
          if viewModel.loadingSongID == song.id {
            ProgressView()
          }
        }
      }
    }
    .alert("出错了", isPresented: Binding(
      get: { viewModel.errorMessage != nil },
      set: { if !$0 { viewModel.errorMessage = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
  }
}
```

- [x] **Step 3: 更新 RootView**

`LxMusic/App/RootView.swift`：

```swift
import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @StateObject private var library: LibraryViewModel

  init(container: AppContainer) {
    self.container = container
    _library = StateObject(wrappedValue: LibraryViewModel(container: container))
  }

  var body: some View {
    NavigationView {
      LibraryView(viewModel: library)
        .navigationTitle("歌单")
    }
    .task {
      await library.loadScript()
    }
  }
}
```

- [x] **Step 4: 构建**

Run:
```bash
xcodegen generate
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Expected: `** BUILD SUCCEEDED **`。

- [x] **Step 5: 提交**

```bash
git add LxMusic/Features/Library LxMusic/App/RootView.swift LxMusic.xcodeproj
git commit -m "feat: add library screen and view model"
```

---

### Task 13: 迷你播放器与设置页（导入脚本）

**Files:**
- Create: `LxMusic/Features/Player/MiniPlayerView.swift`
- Create: `LxMusic/Features/Settings/SettingsView.swift`
- Create: `LxMusic/Features/Settings/DocumentPicker.swift`
- Modify: `LxMusic/App/RootView.swift`

- [x] **Step 1: 实现 MiniPlayerView**

`LxMusic/Features/Player/MiniPlayerView.swift`：

```swift
import SwiftUI

struct MiniPlayerView: View {
  @ObservedObject var player: PlayerEngine

  var body: some View {
    if let current = player.current {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(current.name)
            .font(.subheadline)
            .lineLimit(1)
          Text(current.singer)
            .font(.caption)
            .foregroundColor(.secondary)
            .lineLimit(1)
        }
        Spacer()
        Button {
          player.toggle()
        } label: {
          Image(systemName: player.state.isPlaying ? "pause.fill" : "play.fill")
            .font(.title3)
        }
      }
      .padding(.horizontal)
      .padding(.vertical, 10)
      .background(.ultraThinMaterial)
    }
  }
}
```

- [x] **Step 2: 实现 DocumentPicker**

`LxMusic/Features/Settings/DocumentPicker.swift`：

```swift
import SwiftUI
import UniformTypeIdentifiers

struct DocumentPicker: UIViewControllerRepresentable {
  let onPick: (URL) -> Void

  func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
    let type = UTType(filenameExtension: "js") ?? .plainText
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [type])
    picker.allowsMultipleSelection = false
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

  func makeCoordinator() -> Coordinator {
    Coordinator(onPick: onPick)
  }

  final class Coordinator: NSObject, UIDocumentPickerDelegate {
    private let onPick: (URL) -> Void

    init(onPick: @escaping (URL) -> Void) {
      self.onPick = onPick
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
      guard let url = urls.first else { return }
      onPick(url)
    }
  }
}
```

- [x] **Step 3: 实现 SettingsView**

`LxMusic/Features/Settings/SettingsView.swift`：

```swift
import SwiftUI

struct SettingsView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var library: LibraryViewModel

  @State private var showPicker = false
  @State private var importError: String?

  var body: some View {
    List {
      Section("音源脚本") {
        HStack {
          Text("当前")
          Spacer()
          Text(library.scriptName)
            .foregroundColor(.secondary)
        }
        Button("导入脚本…") {
          showPicker = true
        }
      }
      if let error = library.scriptError {
        Section("状态") {
          Text(error)
            .foregroundColor(.red)
        }
      }
    }
    .navigationTitle("设置")
    .sheet(isPresented: $showPicker) {
      DocumentPicker { url in
        do {
          try container.scriptStore.importScript(from: url)
          Task { await library.loadScript() }
        } catch {
          importError = error.localizedDescription
        }
      }
    }
    .alert("导入失败", isPresented: Binding(
      get: { importError != nil },
      set: { if !$0 { importError = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(importError ?? "")
    }
    .task {
      await library.loadScript()
    }
  }
}
```

> **实现记录（偏差）：** 初版用 `.sheet` 包 `DocumentPicker`（`UIDocumentPickerViewController` 作为 sheet 根视图），用户反馈选中 js 文件后无任何反应。根因是远程文档选择器被嵌入 SwiftUI sheet 层级后 `didPickDocumentsAt` 不回调，且导入失败时 alert 与 sheet 同时呈现会被吞掉。现改为 `DocumentPickerPresenter` 直接以 modal 方式从当前顶层控制器 present（`asCopy: true`，`directoryURL` 指向 App Documents），并区分导入成功/失败弹窗；`project.yml` 增加 `UIFileSharingEnabled` 与 `LSSupportsOpeningDocumentsInPlace` 便于用户把脚本放进 App 的「文件」目录。

- [x] **Step 4: 更新 RootView（导航与迷你播放器）**

`LxMusic/App/RootView.swift`：

```swift
import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @StateObject private var library: LibraryViewModel

  init(container: AppContainer) {
    self.container = container
    _library = StateObject(wrappedValue: LibraryViewModel(container: container))
  }

  var body: some View {
    NavigationView {
      LibraryView(viewModel: library)
        .navigationTitle("歌单")
        .toolbar {
          NavigationLink(destination: SettingsView(container: container, library: library)) {
            Image(systemName: "gearshape")
          }
        }
    }
    .safeAreaInset(edge: .bottom) {
      MiniPlayerView(player: container.player)
    }
    .task {
      await library.loadScript()
    }
  }
}
```

- [x] **Step 5: 构建**

Run:
```bash
xcodegen generate
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Expected: `** BUILD SUCCEEDED **`。

- [x] **Step 6: 提交**

```bash
git add LxMusic/Features LxMusic/App/RootView.swift LxMusic.xcodeproj
git commit -m "feat: add mini player and script import settings"
```

---

### Task 14: 集成验证与真机打包

**Files:**
- Modify: `LxMusic/Resources/sample_songs.json`（替换为真实 `musicInfo`）

- [x] **Step 1: 运行全部单元测试**

Run:
```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected: `** TEST SUCCEEDED **`。

- [x] **Step 2: 模拟器启动验证脚本加载**

Run:
```bash
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' build
xcrun simctl boot "iPhone 16" || true
xcrun simctl install booted "$(xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -showBuildSettings -configuration Debug | awk -F' = ' '/ BUILT_PRODUCTS_DIR /{print $2}' | head -1)/LxMusic.app"
xcrun simctl launch booted com.hopedeng.lxmusic
```

Expected: App 启动，设置页显示「内置音源」，无红色错误。

- [ ] **Step 3: 用真实歌曲信息验证取 URL**

将 `LxMusic/Resources/sample_songs.json` 中的 `meta` 替换为真实歌曲信息（对应 `source` 平台的 `hash`/`songmid`/`songId`），然后：

Run:
```bash
xcodegen generate
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16' build
```

Expected: 点击歌曲后开始播放；若失败，设置页/弹窗会展示具体错误。

- [x] **Step 4: 构建未签名 Release archive**

Run:
```bash
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -archivePath /tmp/lx-ios-native/LxMusic.xcarchive archive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
```

Expected: `** ARCHIVE SUCCEEDED **`。

- [x] **Step 5: 打包 ipa**

Run:
```bash
rm -rf /tmp/lx-ios-native/ipa && mkdir -p /tmp/lx-ios-native/ipa/Payload
cp -R /tmp/lx-ios-native/LxMusic.xcarchive/Products/Applications/LxMusic.app /tmp/lx-ios-native/ipa/Payload/
cd /tmp/lx-ios-native/ipa && zip -qry /tmp/lx-ios-native/LxMusic-unsigned.ipa Payload
```

Expected: 生成 `/tmp/lx-ios-native/LxMusic-unsigned.ipa`。

> **实现记录：** 已生成 114 KB 未签名 ipa（arm64，MinOS 15.0，0.1.0，`com.hopedeng.lxmusic`），副本在仓库根目录 `LxMusic-unsigned.ipa`（已被 `.gitignore` 忽略）。模拟器启动后 `current.json` 已写入「内置音源」，并新增 `testBundledDefaultScriptInitializes` 验证内置脚本可在 JSC 中完成 init（kw/kg/tx/wy/mg）。Step 3 与 Step 6 仍需真实歌曲 `meta` 与真机验证。

- [ ] **Step 6: 真机验收**

用 TrollStore 安装 ipa，逐项验证：

- 启动不崩溃。
- 设置页显示音源脚本名称。
- 点击示例歌曲可播放。
- 切后台继续播放。
- 锁屏显示标题/艺人，播放/暂停/切歌可用。

- [ ] **Step 7: 提交**

```bash
git add LxMusic/Resources/sample_songs.json
git commit -m "chore: wire real sample song metadata"
```

---

### Task 15: README 与运行说明

**Files:**
- Create: `README.md`

- [x] **Step 1: 写 README**

`README.md`：

```markdown
# LxMusic (iOS)

原生 iOS 版音乐播放器，当前完成纵向切片：示例歌单 → JavaScriptCore 音源脚本 → AVPlayer 播放 → 后台/锁屏控制。

## 环境

- Xcode 16+
- XcodeGen（`brew install xcodegen` 或使用现有安装）
- iOS 15.0+

## 生成与运行

```bash
xcodegen generate
open LxMusic.xcodeproj
```

命令行构建：

```bash
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,name=iPhone 16' build
```

测试：

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

## 音源脚本

- 首次启动会安装 `LxMusic/Resources/default-source.js`。
- 设置页可从「文件」导入其他 `.js` 音源脚本。
- 脚本在 JavaScriptCore 中运行，宿主提供 HTTP、定时器、Base64、MD5、AES、RSA。

## 未完成

搜索、歌单持久化、歌词、下载、同步、主题、本地音乐。
```

- [x] **Step 2: 提交**

```bash
git add README.md
git commit -m "docs: add project readme"
```

---

## 自检

- **Spec 覆盖**：工程/技术栈（Task 1）、JSC 协议（Task 6–8）、宿主加密（Task 2–4）、HTTP（Task 5）、脚本管理（Task 9）、播放与锁屏（Task 10）、示例数据与默认脚本（Task 11）、歌单与迷你播放器（Task 12–13）、测试与真机验收（Task 14）、文档（Task 15）。
- **无占位符**：所有步骤含可执行代码或明确命令；`sample_songs.json` 的示例 meta 在 Task 14 Step 3 明确要求替换为真实值。
- **类型一致性**：`ScriptMeta`、`InitInfo`、`MusicInfo`、`SourceRuntimeError`、`HTTPClient` 的签名在任务间保持一致；`SourceRuntime.musicURL(source:musicInfo:quality:)` 与 `LibraryViewModel` 调用一致。

# 五平台在线搜索与排行榜 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在原生 iOS 应用中通过 JavaScriptCore 复用 Android 版 musicSdk，提供 kw/kg/tx/wy/mg 五平台歌曲搜索、搜索联想、热搜、搜索历史、排行榜、歌单搜索/分类/详情，并把播放升级为全局队列。

**Architecture:** 新增 `Vendor/music-sdk`（同步 Android 源码 + 本地 shim）与 `Tools/music-sdk`（esbuild 打包为 IIFE 资源）。`MusicSDKRuntime` 在独立 `JSContext` 中加载 bundle，通过全局 block 提供同步 crypto 与异步 HTTP 桥。`OnlineSourceService` 负责调用与 JSON 解码，`SearchViewModel`/`LeaderboardViewModel` 驱动 SwiftUI。`ScriptSourceManager` 与 `PlaybackController` 从 `LibraryViewModel` 拆出，搜索/榜单/歌单结果统一进入全局队列播放。

**Tech Stack:** Swift 5.9 / SwiftUI / JavaScriptCore / URLSession / CommonCrypto / CryptoKit / Node.js 20 + esbuild / Vendor Android musicSdk (kw,kg,tx,wy,mg) / XCTest。

---

## 文件结构

**新增：**

- `Tools/music-sdk/package.json` — esbuild 与 polyfill 依赖
- `Tools/music-sdk/sync.sh` — 从 `../lx-music-mobile` 同步 musicSdk 源码
- `Tools/music-sdk/build.mjs` — 打包为 `LxMusic/Resources/music-sdk.js`
- `Tools/music-sdk/entry.js` — 暴露 `__lx_msdk_call__`
- `Tools/music-sdk/smoke.mjs` — Node 离线冒烟测试
- `Vendor/music-sdk/src/utils/index.js` — `decodeName/formatPlayTime/...` shim
- `Vendor/music-sdk/src/utils/utils.js` — `toMD5/formatSingerName` shim
- `Vendor/music-sdk/src/utils/request.js` — `httpFetch` 异步桥 shim
- `Vendor/music-sdk/src/utils/nativeModules/crypto.js` — crypto 同步桥 shim
- `Vendor/music-sdk/src/store/setting/state.js` — settings shim
- `Vendor/music-sdk/shims/quick-md5.js` — `stringMd5` shim
- `Vendor/music-sdk/shims/quick-base64.js` — `btoa/atob` shim
- `Vendor/music-sdk/android-commit.txt` — 同步来源 commit
- `LxMusic/Resources/music-sdk.js` — 构建产物（提交）
- `LxMusic/Core/OnlineSources/MusicSDKRuntime.swift`
- `LxMusic/Core/OnlineSources/OnlineModels.swift`
- `LxMusic/Core/OnlineSources/OnlineSourceService.swift`
- `LxMusic/Core/OnlineSources/OnlineSourceCache.swift`
- `LxMusic/Core/SourceEngine/ScriptSourceManager.swift`
- `LxMusic/Core/Playback/PlaybackController.swift`
- `LxMusic/Features/Search/SearchViewModel.swift`
- `LxMusic/Features/Search/SearchView.swift`
- `LxMusic/Features/Search/SearchHistoryStore.swift`
- `LxMusic/Features/SongList/SongListDetailView.swift`
- `LxMusic/Features/Leaderboard/LeaderboardViewModel.swift`
- `LxMusic/Features/Leaderboard/LeaderboardView.swift`
- `LxMusic/Features/Leaderboard/BoardDetailView.swift`
- `LxMusicTests/CryptoOnlineTests.swift`
- `LxMusicTests/MusicSDKRuntimeTests.swift`
- `LxMusicTests/OnlineModelsTests.swift`
- `LxMusicTests/OnlineSourceServiceTests.swift`
- `LxMusicTests/PlaybackControllerTests.swift`
- `LxMusicTests/OnlineSourceCacheTests.swift`
- 测试 fixture 在测试文件中内联为字符串，不新增资源文件。

**修改：**

- `LxMusic/Core/Crypto/CryptoPrimitives.swift` — 增加通用 MD5、SHA1
- `LxMusic/Core/Crypto/AESCipher.swift` — 增加解密
- `LxMusic/Core/Network/HTTPClient.swift` — 增加 `HTTPRequesting` 协议
- `LxMusic/Core/SourceEngine/SourceModels.swift` — 增加 `sourceUnsupported` 错误
- `LxMusic/Models/MusicInfo.swift` — `JSONValue` 支持数组/字典；`MusicInfo` 增加 `albumName/picUrl` 与显式 init
- `LxMusic/App/AppContainer.swift` — 装配 runtime/service/sourceManager/playback
- `LxMusic/App/RootView.swift` — 底部 TabView
- `LxMusic/Features/Library/LibraryView.swift` — 使用 `ScriptSourceManager` + `PlaybackController`
- `LxMusic/Features/Settings/SettingsView.swift` — 使用 `ScriptSourceManager`
- 删除 `LxMusic/Features/Library/LibraryViewModel.swift`
- `project.yml` — ATS 配置；`LxMusic/Info.plist` 由 xcodegen 生成
- `README.md` — 构建/同步说明
- `.gitignore` — 忽略 `Tools/music-sdk/node_modules`

**职责边界：**

- `MusicSDKRuntime`：只负责 JSC 生命周期、桥、超时；不解析业务 JSON。
- `OnlineSourceService`：只负责调用 `MusicSDKRuntime` + 解码 + 缓存；不持有 UI 状态。
- `OnlineModels`：只负责源数据模型与 `OnlineSong -> MusicInfo` 映射。
- `ScriptSourceManager`：脚本音源的加载/能力查询/取播放 URL。
- `PlaybackController`：全局队列、循环、加载态、错误；不关心 URL 从哪来。
- `SearchViewModel` / `LeaderboardViewModel`：页面状态与分页；不做网络细节。
- 视图：只渲染状态与转发动作。

**统一测试命令（后续任务复用）：**

```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/<TestClass>
```

---

### Task 1: 补齐在线源所需加密原语

**Files:**
- Modify: `LxMusic/Core/Crypto/CryptoPrimitives.swift`
- Modify: `LxMusic/Core/Crypto/AESCipher.swift`
- Test: `LxMusicTests/CryptoOnlineTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/CryptoOnlineTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class CryptoOnlineTests: XCTestCase {
  private let keyB64 = CryptoPrimitives.base64Encode("0123456789abcdef")
  private let ivB64 = "AAECAwQFBgcICQoLDA0ODw=="

  func testMD5HexUsesRawUTF8() {
    XCTAssertEqual(CryptoPrimitives.md5Hex("hello"), "5d41402abc4b2a76b9719d911017c592")
    XCTAssertEqual(CryptoPrimitives.md5Hex("a+b"), "65c884f742c8591808a121a828bc09f8")
  }

  func testSHA1Hex() {
    XCTAssertEqual(CryptoPrimitives.sha1Hex("hello"), "aaf4c61ddcc5e8a2dabede0f3b482cd9aea9434d")
  }

  func testAESDecryptECBNoPadding() {
    let encrypted = AESCipher.encrypt(
      dataB64: CryptoPrimitives.base64Encode("abcdefghijklmnop"),
      keyB64: keyB64,
      ivB64: "",
      modeString: "AES"
    )
    XCTAssertEqual(encrypted, "hWJ98EUed0DrJgsd8fT8ZA==")
    XCTAssertEqual(
      AESCipher.decrypt(dataB64: encrypted, keyB64: keyB64, ivB64: "", modeString: "AES"),
      "abcdefghijklmnop"
    )
  }

  func testAESECBHandlesMultipleBlocks() {
    let plain = "abcdefghijklmnopabcdefghijklmnop"
    let encrypted = AESCipher.encrypt(
      dataB64: CryptoPrimitives.base64Encode(plain),
      keyB64: keyB64,
      ivB64: "",
      modeString: "AES"
    )
    XCTAssertEqual(encrypted, "hWJ98EUed0DrJgsd8fT8ZIViffBFHndA6yYLHfH0/GQ=")
    XCTAssertEqual(
      AESCipher.decrypt(dataB64: encrypted, keyB64: keyB64, ivB64: "", modeString: "AES"),
      plain
    )
  }

  func testAESDecryptCBCPKCS7() {
    let encrypted = AESCipher.encrypt(
      dataB64: CryptoPrimitives.base64Encode("hello world"),
      keyB64: keyB64,
      ivB64: ivB64,
      modeString: "AES/CBC/PKCS7Padding"
    )
    XCTAssertEqual(encrypted, "OQaYvr78d5eogNH32Thzqw==")
    XCTAssertEqual(
      AESCipher.decrypt(
        dataB64: encrypted,
        keyB64: keyB64,
        ivB64: ivB64,
        modeString: "AES/CBC/PKCS7Padding"
      ),
      "hello world"
    )
  }

  func testAESDecryptRejectsInvalidInput() {
    XCTAssertNil(AESCipher.decrypt(dataB64: "%%%", keyB64: keyB64, ivB64: "", modeString: "AES"))
    XCTAssertNil(AESCipher.decrypt(dataB64: "AAAA", keyB64: keyB64, ivB64: "", modeString: "AES"))
  }
}
```

- [x] **Step 2: 运行测试确认失败**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/CryptoOnlineTests
```

Expected: 编译失败，`md5Hex` / `sha1Hex` / `decrypt` 不存在。

- [x] **Step 3: 实现**

在 `CryptoPrimitives.swift` 的 `enum CryptoPrimitives {` 内追加：

```swift
  static func md5Hex(_ string: String) -> String {
    let digest = Insecure.MD5.hash(data: Data(string.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }

  static func sha1Hex(_ string: String) -> String {
    let digest = Insecure.SHA1.hash(data: Data(string.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
  }
```

在 `AESCipher.swift` 中把 `encrypt(data:key:iv:mode:)` 的 `options` 行替换为：

```swift
    let options: CCOptions = mode == .cbcPKCS7
      ? CCOptions(kCCOptionPKCS7Padding)
      : CCOptions(kCCOptionECBMode)
```

然后追加解密实现：

```swift
  static func decrypt(dataB64: String, keyB64: String, ivB64: String, modeString: String) -> String? {
    guard let encrypted = CryptoPrimitives.base64Decode(dataB64),
          let key = CryptoPrimitives.base64Decode(keyB64) else {
      return nil
    }
    let iv = ivB64.isEmpty ? Data() : (CryptoPrimitives.base64Decode(ivB64) ?? Data())
    let mode: Mode = iv.isEmpty ? .ecbNoPadding : .cbcPKCS7
    guard let plain = decrypt(data: encrypted, key: key, iv: iv, mode: mode) else { return nil }
    return String(data: plain, encoding: .utf8)
  }

  static func decrypt(data: Data, key: Data, iv: Data, mode: Mode) -> Data? {
    var ivBytes = [UInt8](repeating: 0, count: 16)
    if mode == .cbcPKCS7 {
      let prefix = [UInt8](iv.prefix(16))
      for (index, byte) in prefix.enumerated() {
        ivBytes[index] = byte
      }
    }

    let options: CCOptions = mode == .cbcPKCS7
      ? CCOptions(kCCOptionPKCS7Padding)
      : CCOptions(kCCOptionECBMode)
    var output = [UInt8](repeating: 0, count: data.count + kCCBlockSizeAES128)
    var outputLength = 0
    let status = CCCrypt(
      CCOperation(kCCDecrypt),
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
```

**说明：** 旧实现 ECB 分支未设置 `kCCOptionECBMode`，单块数据碰巧与 ECB 一致，多块数据会退化为 CBC-zeroIV；本步骤一并修正，否则 kw 的多块请求参数无法与 Android 互通。

- [x] **Step 4: 运行测试确认通过**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/CryptoOnlineTests \
  -only-testing:LxMusicTests/AESCipherTests
```

Expected: 全部通过（含既有 `AESCipherTests` 单块向量）。

同时运行既有测试，确认未破坏旧加密行为：

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/CryptoPrimitivesTests \
  -only-testing:LxMusicTests/RSACipherTests
```

Expected: 全部通过。

- [x] **Step 5: 提交**

```bash
git add LxMusic/Core/Crypto/CryptoPrimitives.swift LxMusic/Core/Crypto/AESCipher.swift LxMusicTests/CryptoOnlineTests.swift
git commit -m "feat: add sha1/aes-decrypt primitives for online sources"
```

---

### Task 2: 同步 musicSdk 源码并打包为 JSC 资源

**Files:**
- Create: `Tools/music-sdk/package.json`
- Create: `Tools/music-sdk/sync.sh`
- Create: `Tools/music-sdk/build.mjs`
- Create: `Tools/music-sdk/entry.js`
- Create: `Tools/music-sdk/smoke.mjs`
- Create: `Vendor/music-sdk/src/utils/index.js`
- Create: `Vendor/music-sdk/src/utils/utils.js`
- Create: `Vendor/music-sdk/src/utils/request.js`
- Create: `Vendor/music-sdk/src/utils/nativeModules/crypto.js`
- Create: `Vendor/music-sdk/src/store/setting/state.js`
- Create: `Vendor/music-sdk/shims/quick-md5.js`
- Create: `Vendor/music-sdk/shims/quick-base64.js`
- Create: `LxMusic/Resources/music-sdk.js`（构建产物）
- Modify: `.gitignore`

- [x] **Step 1: 创建 `Tools/music-sdk/package.json`**

```json
{
  "name": "lx-music-sdk-bundle",
  "private": true,
  "type": "module",
  "scripts": {
    "build": "node build.mjs",
    "smoke": "node smoke.mjs",
    "sync": "bash sync.sh"
  },
  "devDependencies": {
    "esbuild": "^0.25.0"
  },
  "dependencies": {
    "buffer": "^6.0.3",
    "he": "^1.2.0",
    "pako": "^2.1.0"
  }
}
```

- [x] **Step 2: 创建 `Tools/music-sdk/sync.sh` 并赋可执行权限**

```bash
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRC="$ROOT/../lx-music-mobile"
DST="$ROOT/Vendor/music-sdk"

if [ ! -d "$SRC/src/utils/musicSdk" ]; then
  echo "musicSdk source not found: $SRC/src/utils/musicSdk" >&2
  exit 1
fi

COMMIT="$(git -C "$SRC" rev-parse --short HEAD)"

mkdir -p "$DST/src/utils" "$DST/src/store/setting" "$DST/shims"
rm -rf "$DST/src/utils/musicSdk"
cp -R "$SRC/src/utils/musicSdk" "$DST/src/utils/musicSdk"
rm -rf "$DST/src/utils/musicSdk/bd"

printf '%s\n' "$COMMIT" > "$DST/android-commit.txt"
echo "synced musicSdk @ $COMMIT"
```

```bash
chmod +x Tools/music-sdk/sync.sh
```

- [x] **Step 3: 创建 JS shim 文件**

`Vendor/music-sdk/src/utils/index.js`：

```js
import he from 'he'

const numFix = n => (n < 10 ? `0${n}` : `${n}`)

export const sizeFormate = size => {
  if (!size) return '0 B'
  const units = ['B', 'KiB', 'MiB', 'GiB', 'TiB']
  const number = Math.floor(Math.log(size) / Math.log(1024))
  return `${(size / Math.pow(1024, number)).toFixed(2)} ${units[number]}`
}

const toDateObj = date => {
  if (!date) return ''
  if (typeof date === 'string') {
    if (!date.includes('T')) date = date.split('.')[0].replace(/-/g, '/')
    date = new Date(date)
  } else if (typeof date === 'number') {
    date = new Date(date)
  }
  return date instanceof Date && !Number.isNaN(date.getTime()) ? date : ''
}

export const dateFormat = (_date, format = 'Y-M-D h:m:s') => {
  const date = toDateObj(_date)
  if (!date) return ''
  return format
    .replace('Y', date.getFullYear().toString())
    .replace('M', numFix(date.getMonth() + 1))
    .replace('D', numFix(date.getDate()))
    .replace('h', numFix(date.getHours()))
    .replace('m', numFix(date.getMinutes()))
    .replace('s', numFix(date.getSeconds()))
}

export const dateFormat2 = time => {
  const differ = Math.trunc((Date.now() - time) / 1000)
  if (differ < 60) return `${differ}秒前`
  if (differ < 3600) return `${Math.trunc(differ / 60)}分钟前`
  if (differ < 86400) return `${Math.trunc(differ / 3600)}小时前`
  return dateFormat(time)
}

export const formatPlayCount = num => {
  if (num > 100000000) return `${Math.trunc(num / 10000000) / 10}亿`
  if (num > 10000) return `${Math.trunc(num / 1000) / 10}万`
  return String(num)
}

export const decodeName = (str = '') => (str ? he.decode(str) : '')

export const formatPlayTime = time => {
  const m = Math.trunc(time / 60)
  const s = Math.trunc(time % 60)
  return m === 0 && s === 0 ? '--/--' : `${numFix(m)}:${numFix(s)}`
}
```

`Vendor/music-sdk/src/utils/utils.js`：

```js
import { decodeName } from './index'

const callCrypto = (op, payload) => {
  const raw = globalThis.__lx_msdk_crypto__(op, JSON.stringify(payload))
  const result = JSON.parse(raw)
  if (!result.ok) throw new Error(result.error)
  return result.value
}

export const toMD5 = str => callCrypto('md5Hex', { text: String(str) })

export const formatSingerName = (singers, nameKey = 'name', join = '、') => {
  if (Array.isArray(singers)) {
    return decodeName(singers.map(item => item[nameKey]).filter(Boolean).join(join))
  }
  return decodeName(String(singers ?? ''))
}
```

`Vendor/music-sdk/src/utils/request.js`：

```js
const pending = new Map()
let nextId = 1

function request(url, options = {}) {
  const id = nextId++
  const headers = { Accept: 'application/json', ...(options.headers || {}) }
  const payload = { url, method: (options.method || 'get').toUpperCase(), headers }
  if (options.timeout) payload.timeout = options.timeout

  if (options.form) {
    headers['Content-Type'] = 'application/x-www-form-urlencoded'
    payload.body = Object.entries(options.form)
      .map(([key, value]) => `${encodeURIComponent(key)}=${encodeURIComponent(value)}`)
      .join('&')
  } else if (options.body != null) {
    if (typeof options.body === 'string') {
      payload.body = options.body
    } else {
      headers['Content-Type'] = headers['Content-Type'] || 'application/json'
      payload.body = JSON.stringify(options.body)
    }
  }

  let resolveFn
  let rejectFn
  const promise = new Promise((resolve, reject) => {
    resolveFn = resolve
    rejectFn = reject
  })
  pending.set(id, { resolve: resolveFn, reject: rejectFn })

  globalThis.__lx_msdk_http__(id, JSON.stringify(payload))

  return {
    promise: promise.then(resp => {
      if (resp.error) throw new Error(resp.error)
      let body = resp.body
      try { body = JSON.parse(body) } catch (e) {}
      return {
        statusCode: resp.status,
        statusMessage: '',
        headers: resp.headers || {},
        body,
        url,
      }
    }),
    cancelHttp() {
      const ctx = pending.get(id)
      if (!ctx) return
      pending.delete(id)
      globalThis.__lx_msdk_http_cancel__(id)
      ctx.reject(new Error('Aborted'))
    },
  }
}

globalThis.__lx_msdk_http_done__ = (id, json) => {
  const ctx = pending.get(id)
  if (!ctx) return
  pending.delete(id)
  try {
    ctx.resolve(JSON.parse(json))
  } catch (error) {
    ctx.reject(error)
  }
}

export const httpFetch = (url, options) => request(url, options)

export const httpGet = (url, options, callback) => {
  if (typeof options === 'function') {
    callback = options
    options = {}
  }
  const current = request(url, { ...(options || {}), method: 'get' })
  current.promise
    .then(resp => callback(null, resp, resp.body))
    .catch(error => callback(error, null, null))
}
```

`Vendor/music-sdk/src/utils/nativeModules/crypto.js`：

```js
export const AES_MODE = {
  CBC_128_PKCS7Padding: 'AES/CBC/PKCS7Padding',
  ECB_128_NoPadding: 'AES',
}

export const RSA_PADDING = {
  OAEPWithSHA1AndMGF1Padding: 'RSA/ECB/OAEPWithSHA1AndMGF1Padding',
  NoPadding: 'RSA/ECB/NoPadding',
}

const call = (op, payload) => {
  const raw = globalThis.__lx_msdk_crypto__(op, JSON.stringify(payload))
  const result = JSON.parse(raw)
  if (!result.ok) throw new Error(result.error)
  return result.value
}

export const aesEncryptSync = (text, key, vi, mode) =>
  call('aesEncrypt', {
    text: String(text),
    key: String(key),
    vi: String(vi ?? ''),
    mode: String(mode),
  })

export const aesDecryptSync = (text, key, vi, mode) =>
  call('aesDecrypt', {
    text: String(text),
    key: String(key),
    vi: String(vi ?? ''),
    mode: String(mode),
  })

export const hashSHA1 = async text => call('sha1Hex', { text: String(text) })

export const rsaEncryptSync = (text, key, padding) =>
  call('rsaEncrypt', {
    text: String(text),
    key: String(key)
      .replace(/-----(BEGIN|END) PUBLIC KEY-----/g, '')
      .replace(/\s+/g, ''),
    padding: String(padding),
  })
```

`Vendor/music-sdk/src/store/setting/state.js`：

```js
export default {
  setting: {
    'common.apiSource': 'temp_api',
    'player.quality': '128k',
  },
}
```

`Vendor/music-sdk/shims/quick-md5.js`：

```js
const call = payload => {
  const raw = globalThis.__lx_msdk_crypto__('md5Hex', JSON.stringify(payload))
  const result = JSON.parse(raw)
  if (!result.ok) throw new Error(result.error)
  return result.value
}

export const stringMd5 = str => call({ text: String(str) })

export default { stringMd5 }
```

`Vendor/music-sdk/shims/quick-base64.js`：

```js
import { Buffer } from 'buffer'

export const btoa = input => Buffer.from(String(input), 'binary').toString('base64')
export const atob = input => Buffer.from(String(input), 'base64').toString('binary')
```

- [x] **Step 4: 创建 `Tools/music-sdk/entry.js`、`build.mjs`、`smoke.mjs`**

`Tools/music-sdk/entry.js`：

```js
import kw from '../../Vendor/music-sdk/src/utils/musicSdk/kw/index.js'
import kg from '../../Vendor/music-sdk/src/utils/musicSdk/kg/index.js'
import tx from '../../Vendor/music-sdk/src/utils/musicSdk/tx/index.js'
import wy from '../../Vendor/music-sdk/src/utils/musicSdk/wy/index.js'
import mg from '../../Vendor/music-sdk/src/utils/musicSdk/mg/index.js'

const sources = { kw, kg, tx, wy, mg }

globalThis.__lx_msdk_call__ = async function (callID, source, module, method, argsJSON) {
  let payload
  try {
    const target = sources[source] && sources[source][module]
    if (!target || typeof target[method] !== 'function') {
      throw new Error(`unsupported method: ${source}.${module}.${method}`)
    }
    const args = argsJSON ? JSON.parse(argsJSON) : []
    const result = await target[method](...args)
    payload = { ok: true, result: result === undefined ? null : result }
  } catch (error) {
    payload = { ok: false, error: String((error && error.message) || error) }
  }

  const json = JSON.stringify(payload)
  if (typeof globalThis.__lx_msdk_call_done__ === 'function') {
    globalThis.__lx_msdk_call_done__(callID, json)
  }
  return json
}
```

`Tools/music-sdk/build.mjs`：

```js
import { build } from 'esbuild'
import { fileURLToPath } from 'node:url'
import path from 'node:path'

const toolsDir = path.dirname(fileURLToPath(import.meta.url))
const root = path.resolve(toolsDir, '../..')
const vendor = path.join(root, 'Vendor/music-sdk')

await build({
  absWorkingDir: toolsDir,
  entryPoints: [path.join(toolsDir, 'entry.js')],
  outfile: path.join(root, 'LxMusic/Resources/music-sdk.js'),
  bundle: true,
  format: 'iife',
  platform: 'browser',
  target: ['safari15'],
  nodePaths: [path.join(toolsDir, 'node_modules')],
  define: {
    global: 'globalThis',
    'process.env.NODE_ENV': '"production"',
  },
  alias: {
    '@': path.join(vendor, 'src'),
    'react-native-quick-md5': path.join(vendor, 'shims/quick-md5.js'),
    'react-native-quick-base64': path.join(vendor, 'shims/quick-base64.js'),
  },
  legalComments: 'none',
  logLevel: 'info',
})
```

`Tools/music-sdk/smoke.mjs`：

```js
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const toolsDir = path.dirname(fileURLToPath(import.meta.url))
const code = readFileSync(path.join(toolsDir, '../../LxMusic/Resources/music-sdk.js'), 'utf8')

let finishCall
const sandbox = {
  console,
  __lx_msdk_crypto__: () => JSON.stringify({ ok: false, error: 'crypto not used in smoke test' }),
  __lx_msdk_http_cancel__: () => {},
  __lx_msdk_http__: id => {
    const fixture = {
      status: 200,
      headers: {},
      body: JSON.stringify({ code: 200, data: { tagvalue: [{ key: '测试热词' }] } }),
    }
    queueMicrotask(() => sandbox.__lx_msdk_http_done__(id, JSON.stringify(fixture)))
  },
  __lx_msdk_call_done__: (_, json) => finishCall(json),
}
sandbox.globalThis = sandbox
vm.createContext(sandbox)
vm.runInContext(code, sandbox)

const result = await new Promise((resolve, reject) => {
  finishCall = resolve
  sandbox.__lx_msdk_call__(1, 'kw', 'hotSearch', 'getList', '[]')
  setTimeout(() => reject(new Error('smoke timeout')), 3000)
})

const payload = JSON.parse(result)
if (!payload.ok) throw new Error(`smoke failed: ${JSON.stringify(payload)}`)
if (!payload.result || payload.result.list[0] !== '测试热词') {
  throw new Error(`unexpected result: ${JSON.stringify(payload.result)}`)
}
console.log('smoke ok:', JSON.stringify(payload.result))
```

- [x] **Step 5: 同步源码、安装依赖并构建**

```bash
bash Tools/music-sdk/sync.sh
npm install --prefix Tools/music-sdk
npm run build --prefix Tools/music-sdk
node Tools/music-sdk/smoke.mjs
```

Expected：`synced musicSdk @ <commit>`、esbuild 输出 `music-sdk.js`、`smoke ok: ...`。

检查产物大小：

```bash
ls -lh LxMusic/Resources/music-sdk.js
```

Expected：文件存在，大小在 100KB～1MB 之间。

- [x] **Step 6: 更新 `.gitignore`**

在文件末尾追加：

```
Tools/music-sdk/node_modules/
```

- [x] **Step 7: 生成工程并构建**

```bash
xcodegen generate
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' build
```

Expected: `** BUILD SUCCEEDED **`。

- [x] **Step 8: 提交**

```bash
git add .gitignore Tools/music-sdk Vendor/music-sdk LxMusic/Resources/music-sdk.js
git commit -m "feat: vendor android musicSdk and bundle for JavaScriptCore"
```

### Task 3: JavaScriptCore 运行时与桥

**Files:**
- Create: `LxMusic/Core/OnlineSources/MusicSDKRuntime.swift`
- Modify: `LxMusic/Core/Network/HTTPClient.swift`（增加 `HTTPRequesting` 协议）
- Test: `LxMusicTests/MusicSDKRuntimeTests.swift`

- [x] **Step 1: 增加 `HTTPRequesting` 协议**

在 `HTTPClient.swift` 末尾追加：

```swift
protocol HTTPRequesting {
  @discardableResult
  func request(
    url: String,
    options: [String: Any],
    completion: @escaping (Result<HTTPResponse, Error>) -> Void
  ) -> () -> Void
}

extension HTTPClient: HTTPRequesting {}
```

- [x] **Step 2: 写失败测试**

`LxMusicTests/MusicSDKRuntimeTests.swift`：

```swift
import XCTest
@testable import LxMusic

private let fixtureScript = """
globalThis.__lx_msdk_call__ = async function (callID, source, module, method, argsJSON) {
  const args = JSON.parse(argsJSON || '[]')
  let payload
  if (method === 'echo') {
    payload = { ok: true, result: args }
  } else if (method === 'md5') {
    payload = JSON.parse(globalThis.__lx_msdk_crypto__('md5Hex', JSON.stringify({ text: args[0] })))
    if (payload.ok) payload = { ok: true, result: payload.value }
  } else if (method === 'fetched') {
    const response = await new Promise(resolve => {
      globalThis.__fixtureResolve = resolve
      globalThis.__lx_msdk_http__(1, JSON.stringify({ url: 'https://fixture.test', method: 'GET', headers: {} }))
    })
    payload = { ok: true, result: response.body }
  } else if (method === 'hang') {
    return
  }
  globalThis.__lx_msdk_call_done__(callID, JSON.stringify(payload))
}
globalThis.__lx_msdk_http_done__ = (id, json) => { globalThis.__fixtureResolve(JSON.parse(json)) }
"""

private final class MockHTTP: HTTPRequesting {
  private(set) var requests: [(String, [String: Any])] = []

  func request(
    url: String,
    options: [String: Any],
    completion: @escaping (Result<HTTPResponse, Error>) -> Void
  ) -> () -> Void {
    requests.append((url, options))
    completion(.success(HTTPResponse(
      statusCode: 200,
      statusMessage: "OK",
      headers: ["X-Test": "1"],
      body: "pong",
      isBinary: false
    )))
    return {}
  }
}

@MainActor
final class MusicSDKRuntimeTests: XCTestCase {
  private func makeRuntime(http: MockHTTP = MockHTTP(), timeout: TimeInterval = 1) throws -> MusicSDKRuntime {
    try MusicSDKRuntime(script: fixtureScript, http: http, timeout: timeout)
  }

  func testEchoRoundTrip() async throws {
    let runtime = try makeRuntime()
    let json = try await runtime.call(
      source: "fixture", module: "test", method: "echo", arguments: ["a", 1]
    )
    let object = try XCTUnwrap(
      try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
    )
    XCTAssertEqual(object["ok"] as? Bool, true)
    XCTAssertEqual((object["result"] as? [Any])?.count, 2)
  }

  func testCryptoBridge() async throws {
    let runtime = try makeRuntime()
    let json = try await runtime.call(
      source: "fixture", module: "test", method: "md5", arguments: ["hello"]
    )
    let object = try XCTUnwrap(
      try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
    )
    XCTAssertEqual(object["result"] as? String, "5d41402abc4b2a76b9719d911017c592")
  }

  func testHTTPBridge() async throws {
    let http = MockHTTP()
    let runtime = try makeRuntime(http: http)
    let json = try await runtime.call(
      source: "fixture", module: "test", method: "fetched", arguments: []
    )
    let object = try XCTUnwrap(
      try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
    )
    XCTAssertEqual(object["result"] as? String, "pong")
    XCTAssertEqual(http.requests.count, 1)
    XCTAssertEqual(http.requests.first?.0, "https://fixture.test")
  }

  func testTimeout() async throws {
    let runtime = try makeRuntime(timeout: 0.1)
    do {
      _ = try await runtime.call(source: "fixture", module: "test", method: "hang", arguments: [])
      XCTFail("expected timeout")
    } catch MusicSDKRuntimeError.callTimeout {
    }
  }

  func testUnknownCallIsRejected() async throws {
    let runtime = try makeRuntime()
    do {
      _ = try await runtime.call(source: "fixture", module: "test", method: "missing", arguments: [])
      XCTFail("expected javascript error")
    } catch MusicSDKRuntimeError.javascript {
    }
  }
}
```

- [x] **Step 3: 运行测试确认失败**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/MusicSDKRuntimeTests
```

Expected: 编译失败，`MusicSDKRuntime` 不存在。

- [x] **Step 4: 实现 `MusicSDKRuntime.swift`**

```swift
import Foundation
import JavaScriptCore

enum MusicSDKRuntimeError: LocalizedError {
  case bundleMissing
  case contextUnavailable
  case scriptMissing
  case javascript(String)
  case callTimeout

  var errorDescription: String? {
    switch self {
    case .bundleMissing:
      return "缺少 music-sdk.js 资源"
    case .contextUnavailable:
      return "无法创建 JavaScript 上下文"
    case .scriptMissing:
      return "music-sdk.js 未导出调用入口"
    case .javascript(let message):
      return "musicSdk 执行失败：\(message)"
    case .callTimeout:
      return "musicSdk 调用超时"
    }
  }
}

final class MusicSDKRuntime {
  private let context: JSContext
  private let http: HTTPRequesting
  private let timeout: TimeInterval
  private let lock = NSLock()
  private var continuations: [Int: CheckedContinuation<String, Error>] = [:]
  private var timeoutTasks: [Int: Task<Void, Never>] = [:]
  private var httpCancels: [Int: () -> Void] = [:]
  private var nextCallID = 1

  convenience init(http: HTTPRequesting = HTTPClient(), timeout: TimeInterval = 25) throws {
    guard let url = Bundle.main.url(forResource: "music-sdk", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      throw MusicSDKRuntimeError.bundleMissing
    }
    try self.init(script: script, http: http, timeout: timeout)
  }

  init(script: String, http: HTTPRequesting = HTTPClient(), timeout: TimeInterval = 25) throws {
    self.http = http
    self.timeout = timeout
    guard let context = JSContext() else {
      throw MusicSDKRuntimeError.contextUnavailable
    }
    self.context = context

    let crypto: @convention(block) (String, String) -> String = { [weak self] op, payload in
      self?.handleCrypto(op: op, payloadJSON: payload)
        ?? Self.response(ok: false, value: nil, error: "runtime released")
    }
    let startHTTP: @convention(block) (Int, String) -> Void = { [weak self] id, json in
      self?.startHTTP(id: id, requestJSON: json)
    }
    let cancelHTTP: @convention(block) (Int) -> Void = { [weak self] id in
      self?.cancelHTTP(id: id)
    }
    let done: @convention(block) (Int, String) -> Void = { [weak self] id, json in
      self?.finishCall(id: id, json: json)
    }

    context.setObject(crypto, forKeyedSubscript: "__lx_msdk_crypto__" as NSString)
    context.setObject(startHTTP, forKeyedSubscript: "__lx_msdk_http__" as NSString)
    context.setObject(cancelHTTP, forKeyedSubscript: "__lx_msdk_http_cancel__" as NSString)
    context.setObject(done, forKeyedSubscript: "__lx_msdk_call_done__" as NSString)

    context.exception = nil
    context.evaluateScript(script)
    if let exception = context.exception {
      throw MusicSDKRuntimeError.javascript(exception.toString() ?? "unknown")
    }
    guard context.objectForKeyedSubscript("__lx_msdk_call__")?.isUndefined == false else {
      throw MusicSDKRuntimeError.scriptMissing
    }
  }

  @discardableResult
  func call(
    source: String,
    module: String,
    method: String,
    arguments: [Any] = []
  ) async throws -> String {
    let argsData = try JSONSerialization.data(withJSONObject: arguments)
    let argsJSON = String(data: argsData, encoding: .utf8) ?? "[]"
    let id = locked {
      defer { nextCallID += 1 }
      return nextCallID
    }

    return try await withCheckedThrowingContinuation { continuation in
      locked { continuations[id] = continuation }

      let task = Task { [weak self] in
        guard let timeout = self?.timeout else { return }
        try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
        guard !Task.isCancelled else { return }
        self?.finishCall(id: id, error: MusicSDKRuntimeError.callTimeout)
      }
      locked { timeoutTasks[id] = task }

      guard let function = context.objectForKeyedSubscript("__lx_msdk_call__"),
            !function.isUndefined else {
        finishCall(id: id, error: MusicSDKRuntimeError.scriptMissing)
        return
      }

      context.exception = nil
      function.call(withArguments: [String(id), source, module, method, argsJSON])
      if let exception = context.exception {
        finishCall(
          id: id,
          error: MusicSDKRuntimeError.javascript(exception.toString() ?? "unknown")
        )
      }
    }
  }

  private func handleCrypto(op: String, payloadJSON: String) -> String {
    guard let payload = decodeObject(payloadJSON) else {
      return Self.response(ok: false, value: nil, error: "invalid payload")
    }
    let text = payload["text"] as? String ?? ""

    switch op {
    case "md5Hex":
      return Self.response(ok: true, value: CryptoPrimitives.md5Hex(text), error: nil)
    case "sha1Hex":
      return Self.response(ok: true, value: CryptoPrimitives.sha1Hex(text), error: nil)
    case "aesEncrypt":
      let output = AESCipher.encrypt(
        dataB64: CryptoPrimitives.base64Encode(text),
        keyB64: payload["key"] as? String ?? "",
        ivB64: payload["vi"] as? String ?? "",
        modeString: payload["mode"] as? String ?? ""
      )
      guard !output.isEmpty else {
        return Self.response(ok: false, value: nil, error: "aes encrypt failed")
      }
      return Self.response(ok: true, value: output, error: nil)
    case "aesDecrypt":
      guard let output = AESCipher.decrypt(
        dataB64: text,
        keyB64: payload["key"] as? String ?? "",
        ivB64: payload["vi"] as? String ?? "",
        modeString: payload["mode"] as? String ?? ""
      ) else {
        return Self.response(ok: false, value: nil, error: "aes decrypt failed")
      }
      return Self.response(ok: true, value: output, error: nil)
    case "rsaEncrypt":
      let output = RSACipher.encrypt(
        dataB64: CryptoPrimitives.base64Encode(text),
        publicKeyBase64DER: payload["key"] as? String ?? "",
        padding: payload["padding"] as? String ?? ""
      )
      guard !output.isEmpty else {
        return Self.response(ok: false, value: nil, error: "rsa encrypt failed")
      }
      return Self.response(ok: true, value: output, error: nil)
    default:
      return Self.response(ok: false, value: nil, error: "unsupported crypto op: \(op)")
    }
  }

  private func startHTTP(id: Int, requestJSON: String) {
    guard let payload = decodeObject(requestJSON),
          let url = payload["url"] as? String else {
      deliverHTTP(id: id, payload: ["error": "invalid request"])
      return
    }

    var options: [String: Any] = [
      "method": payload["method"] as? String ?? "get",
    ]
    if let headers = payload["headers"] as? [String: Any] {
      options["headers"] = headers.reduce(into: [String: String]()) {
        $0[$1.key] = String(describing: $1.value)
      }
    }
    if let body = payload["body"] { options["body"] = body }
    if let timeout = payload["timeout"] { options["timeout"] = timeout }

    let cancel = http.request(url: url, options: options) { [weak self] result in
      DispatchQueue.main.async {
        guard let self else { return }
        switch result {
        case .success(let response):
          self.deliverHTTP(id: id, payload: [
            "status": response.statusCode,
            "headers": response.headers,
            "body": response.body,
          ])
        case .failure(let error):
          self.deliverHTTP(id: id, payload: ["error": error.localizedDescription])
        }
      }
    }
    locked { httpCancels[id] = cancel }
  }

  private func cancelHTTP(id: Int) {
    let cancel = locked { httpCancels.removeValue(forKey: id) }
    cancel?()
  }

  private func deliverHTTP(id: Int, payload: [String: Any]) {
    locked { _ = httpCancels.removeValue(forKey: id) }
    let json = (try? JSONSerialization.data(withJSONObject: payload))
      .flatMap { String(data: $0, encoding: .utf8) }
      ?? "{\"error\":\"encode failed\"}"
    context.objectForKeyedSubscript("__lx_msdk_http_done__")?
      .call(withArguments: [id, json])
  }

  private func finishCall(id: Int, json: String) {
    let pair = locked {
      (continuations.removeValue(forKey: id), timeoutTasks.removeValue(forKey: id))
    }
    pair.1?.cancel()
    pair.0?.resume(returning: json)
  }

  private func finishCall(id: Int, error: Error) {
    let pair = locked {
      (continuations.removeValue(forKey: id), timeoutTasks.removeValue(forKey: id))
    }
    pair.1?.cancel()
    pair.0?.resume(throwing: error)
  }

  private func decodeObject(_ json: String) -> [String: Any]? {
    guard let data = json.data(using: .utf8) else { return nil }
    return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
  }

  private func locked<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }

  private static func response(ok: Bool, value: Any?, error: String?) -> String {
    var object: [String: Any] = ["ok": ok]
    if let value { object["value"] = value }
    if let error { object["error"] = error }
    guard let data = try? JSONSerialization.data(withJSONObject: object),
          let json = String(data: data, encoding: .utf8) else {
      return ok ? "{\"ok\":true,\"value\":\"\"}" : "{\"ok\":false,\"error\":\"encode failed\"}"
    }
    return json
  }

  private static func errorJSON(_ message: String) -> String {
    response(ok: false, value: nil, error: message)
  }
}
```

**注意：** `errorJSON` 若未被其他代码使用会触发警告，可删除；保留时忽略警告即可。

- [x] **Step 5: 运行测试确认通过**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/MusicSDKRuntimeTests
```

Expected: 5 个测试全部通过。

- [x] **Step 6: 提交**

```bash
git add LxMusic/Core/OnlineSources/MusicSDKRuntime.swift \
  LxMusic/Core/Network/HTTPClient.swift LxMusicTests/MusicSDKRuntimeTests.swift
git commit -m "feat: add JavaScriptCore runtime bridging crypto and http"
```

### Task 4: 在线数据模型与 MusicInfo 映射

**Files:**
- Modify: `LxMusic/Models/MusicInfo.swift`
- Create: `LxMusic/Core/OnlineSources/OnlineModels.swift`
- Test: `LxMusicTests/OnlineModelsTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/OnlineModelsTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class OnlineModelsTests: XCTestCase {
  func testJSONValueDecodesNestedStructures() throws {
    let json = #"{"name":"song","types":[{"type":"128k"}],"extra":{"a":1},"ok":true,"none":null}"#
    let value = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))
    XCTAssertEqual(value.objectValue?["name"]?.stringValue, "song")
    XCTAssertEqual(value.objectValue?["types"]?.arrayValue?.first?.objectValue?["type"]?.stringValue, "128k")
    XCTAssertEqual(value.objectValue?["extra"]?.objectValue?["a"]?.intValue, 1)
    XCTAssertEqual(value.objectValue?["ok"]?.boolValue, true)
    XCTAssertEqual(value.objectValue?["none"], .null)
  }

  func testJSONValueRoundTrip() throws {
    let original = JSONValue.object([
      "a": .array([.string("x"), .number(2)]),
      "b": .null,
    ])
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(JSONValue.self, from: data)
    XCTAssertEqual(decoded, original)
  }

  func testOnlineSongMapsToMusicInfo() {
    let raw: [String: JSONValue] = [
      "songmid": .string("mid-1"),
      "name": .string("夜曲"),
      "singer": .string("周杰伦"),
      "source": .string("tx"),
      "interval": .string("03:05"),
      "albumName": .string("十一月的萧邦"),
      "img": .string("https://img.test/cover.jpg"),
      "hash": .string(""),
    ]
    let song = OnlineSong(raw: raw, fallbackSource: "tx")
    XCTAssertEqual(song.id, "mid-1")
    XCTAssertEqual(song.albumName, "十一月的萧邦")
    XCTAssertEqual(song.picUrl, "https://img.test/cover.jpg")

    let music = MusicInfo(onlineSong: song)
    XCTAssertEqual(music.id, "mid-1")
    XCTAssertEqual(music.name, "夜曲")
    XCTAssertEqual(music.singer, "周杰伦")
    XCTAssertEqual(music.source, "tx")
    XCTAssertEqual(music.interval, "03:05")
    XCTAssertEqual(music.albumName, "十一月的萧邦")
    XCTAssertEqual(music.picUrl, "https://img.test/cover.jpg")
    XCTAssertEqual(music.meta["songmid"], .string("mid-1"))
    XCTAssertEqual(music.jsonObject["albumName"] as? String, "十一月的萧邦")
  }

  func testOnlineSongFallsBackToHash() {
    let raw: [String: JSONValue] = [
      "hash": .string("HASH1"),
      "name": .string("song"),
      "singer": .string("singer"),
      "source": .string("kg"),
    ]
    let song = OnlineSong(raw: raw, fallbackSource: "kg")
    XCTAssertEqual(song.id, "HASH1")
    XCTAssertNil(song.albumName)
    XCTAssertNil(song.picUrl)
  }

  func testOnlineSongListParsesFields() {
    let raw: [String: JSONValue] = [
      "id": .string("list-1"),
      "name": .string("华语流行"),
      "author": .string("官方"),
      "img": .string("https://img.test/list.jpg"),
      "total": .number(50),
      "playCount": .string("1.2万"),
      "source": .string("wy"),
    ]
    let list = OnlineSongList(raw: raw, fallbackSource: "wy")
    XCTAssertEqual(list.id, "list-1")
    XCTAssertEqual(list.name, "华语流行")
    XCTAssertEqual(list.author, "官方")
    XCTAssertEqual(list.img, "https://img.test/list.jpg")
    XCTAssertEqual(list.total, 50)
    XCTAssertEqual(list.playCount, "1.2万")
  }

  func testOnlineBoardParsesFields() {
    let raw: [String: JSONValue] = [
      "id": .string("16"),
      "name": .string("飙升榜"),
      "bangid": .string("16"),
      "source": .string("kw"),
    ]
    let board = OnlineBoard(raw: raw, fallbackSource: "kw")
    XCTAssertEqual(board.id, "16")
    XCTAssertEqual(board.name, "飙升榜")
    XCTAssertEqual(board.bangid, "16")
  }
}
```

- [x] **Step 2: 运行测试确认失败**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/OnlineModelsTests
```

Expected: 编译失败，`OnlineSong` / `OnlineSongList` / `OnlineBoard` 不存在。

- [x] **Step 3: 扩展 `MusicInfo.swift`**

用以下内容替换该文件：

```swift
import Foundation

struct MusicInfo: Codable, Equatable, Identifiable {
  let id: String
  let name: String
  let singer: String
  let source: String
  let interval: String?
  let albumName: String?
  let picUrl: String?
  let meta: [String: JSONValue]

  init(
    id: String,
    name: String,
    singer: String,
    source: String,
    interval: String? = nil,
    albumName: String? = nil,
    picUrl: String? = nil,
    meta: [String: JSONValue] = [:]
  ) {
    self.id = id
    self.name = name
    self.singer = singer
    self.source = source
    self.interval = interval
    self.albumName = albumName
    self.picUrl = picUrl
    self.meta = meta
  }

  init(onlineSong: OnlineSong) {
    self.init(
      id: onlineSong.id,
      name: onlineSong.name,
      singer: onlineSong.singer,
      source: onlineSong.source,
      interval: onlineSong.interval,
      albumName: onlineSong.albumName,
      picUrl: onlineSong.picUrl,
      meta: onlineSong.raw
    )
  }

  var jsonObject: [String: Any] {
    var object: [String: Any] = [
      "id": id,
      "name": name,
      "singer": singer,
      "source": source,
    ]
    if let interval = interval { object["interval"] = interval }
    if let albumName = albumName { object["albumName"] = albumName }
    if let picUrl = picUrl { object["picUrl"] = picUrl }
    object["meta"] = meta.mapValues { $0.anyValue }
    return object
  }
}

enum JSONValue: Codable, Equatable {
  case string(String)
  case number(Double)
  case bool(Bool)
  case array([JSONValue])
  case object([String: JSONValue])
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
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else if let value = try? container.decode([String: JSONValue].self) {
      self = .object(value)
    } else {
      self = .null
    }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let value): try container.encode(value)
    case .number(let value): try container.encode(value)
    case .bool(let value): try container.encode(value)
    case .array(let value): try container.encode(value)
    case .object(let value): try container.encode(value)
    case .null: try container.encodeNil()
    }
  }

  var anyValue: Any {
    switch self {
    case .string(let value): return value
    case .number(let value): return value
    case .bool(let value): return value
    case .array(let value): return value.map { $0.anyValue }
    case .object(let value): return value.mapValues { $0.anyValue }
    case .null: return NSNull()
    }
  }

  var stringValue: String? {
    switch self {
    case .string(let value): return value
    case .number(let value):
      return value == value.rounded() ? String(Int(value)) : String(value)
    case .bool(let value): return value ? "true" : "false"
    default: return nil
    }
  }

  var intValue: Int? {
    switch self {
    case .number(let value): return Int(value)
    case .string(let value): return Int(value)
    default: return nil
    }
  }

  var boolValue: Bool? {
    if case .bool(let value) = self { return value }
    return nil
  }

  var arrayValue: [JSONValue]? {
    if case .array(let value) = self { return value }
    return nil
  }

  var objectValue: [String: JSONValue]? {
    if case .object(let value) = self { return value }
    return nil
  }
}
```

- [x] **Step 4: 创建 `OnlineModels.swift`**

```swift
import Foundation

struct OnlineSong: Equatable, Identifiable {
  let id: String
  let name: String
  let singer: String
  let source: String
  let interval: String?
  let albumName: String?
  let picUrl: String?
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String) {
    self.raw = raw
    name = raw["name"]?.stringValue ?? ""
    singer = raw["singer"]?.stringValue ?? ""
    source = raw["source"]?.stringValue ?? fallbackSource
    interval = raw["interval"]?.stringValue
    albumName = raw["albumName"]?.stringValue
    picUrl = (raw["img"] ?? raw["picUrl"])?.stringValue
    id = (raw["songmid"] ?? raw["hash"])?.stringValue
      ?? "\(source)_\(name)_\(singer)"
  }
}

struct OnlineSongList: Equatable, Identifiable {
  let id: String
  let name: String
  let author: String?
  let img: String?
  let total: Int?
  let playCount: String?
  let source: String
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String) {
    self.raw = raw
    name = raw["name"]?.stringValue ?? ""
    author = raw["author"]?.stringValue
    img = raw["img"]?.stringValue
    total = raw["total"]?.intValue
    playCount = (raw["playCount"] ?? raw["play_count"])?.stringValue
    source = raw["source"]?.stringValue ?? fallbackSource
    id = raw["id"]?.stringValue ?? "\(source)_\(name)"
  }
}

struct OnlineBoard: Equatable, Identifiable {
  let id: String
  let name: String
  let bangid: String
  let source: String
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String) {
    self.raw = raw
    name = raw["name"]?.stringValue ?? ""
    bangid = raw["bangid"]?.stringValue ?? raw["id"]?.stringValue ?? ""
    source = raw["source"]?.stringValue ?? fallbackSource
    id = bangid.isEmpty ? "\(source)_\(name)" : bangid
  }
}

struct OnlineSearchResult: Equatable {
  let list: [OnlineSong]
  let allPage: Int
  let total: Int
  let limit: Int
  let source: String
}

struct OnlineBoardListResult: Equatable {
  let list: [OnlineBoard]
  let source: String
}

struct OnlineSongListResult: Equatable {
  let list: [OnlineSongList]
  let allPage: Int
  let total: Int
  let limit: Int
  let source: String
}
```

- [x] **Step 5: 运行测试确认通过**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/OnlineModelsTests
```

Expected: 6 个测试全部通过。

同时运行既有测试，确认 `MusicInfo` 改动未破坏旧代码：

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/PlayerEngineTests \
  -only-testing:LxMusicTests/SourceRuntimeTests
```

Expected: 全部通过。

- [x] **Step 6: 提交**

```bash
git add LxMusic/Models/MusicInfo.swift LxMusic/Core/OnlineSources/OnlineModels.swift \
  LxMusicTests/OnlineModelsTests.swift
git commit -m "feat: add online source models and MusicInfo mapping"
```

### Task 5: 在线源服务与搜索缓存

**Files:**
- Create: `LxMusic/Core/OnlineSources/OnlineSourceService.swift`
- Create: `LxMusic/Core/OnlineSources/OnlineSourceCache.swift`
- Modify: `LxMusic/Core/OnlineSources/MusicSDKRuntime.swift`（增加 `MusicSDKCalling` 协议）
- Modify: `LxMusic/Core/OnlineSources/OnlineModels.swift`（增加 `OnlineTag`）
- Test: `LxMusicTests/OnlineSourceServiceTests.swift`
- Test: `LxMusicTests/OnlineSourceCacheTests.swift`

**接口事实（已核对 Android 源码）：**

- 歌曲搜索：`musicSearch.search(text, page, limit)` → `{list, allPage, total, limit, source}`。
- 联想：仅 kw 的 `tipSearch.search(text)` → `[String]`。
- 热搜：`hotSearch.getList()` → `{source, list:[String]}`。
- 榜单：`leaderboard.getBoards()` → `{list:[{id,name,bangid}], source}`；`leaderboard.getList(bangid, page)` → `{list,total,limit,page,source}`（无 `allPage`，需计算）。
- 歌单搜索：`songList.search(text, page, limit)` → `{list,limit,total,source}`（**五个平台均可用**）。
- 歌单分类：`songList.getTags()` → `{tags, hotTag, source}`；`songList.getList(sortId, tagId, page)` → `{list,total,page,limit,source}`。
- 歌单详情：`songList.getListDetail(id, page)` → `{list,total,page,limit,source}`。

- [x] **Step 1: 增加调用协议与 `OnlineTag`**

在 `MusicSDKRuntime.swift` 的 `MusicSDKRuntime` 类之前追加：

```swift
protocol MusicSDKCalling {
  func call(source: String, module: String, method: String, arguments: [Any]) async throws -> String
}

extension MusicSDKRuntime: MusicSDKCalling {}
```

在 `OnlineModels.swift` 末尾追加：

```swift
struct OnlineTag: Equatable, Identifiable {
  let id: String
  let name: String
  let source: String
  let raw: [String: JSONValue]

  init(raw: [String: JSONValue], fallbackSource: String) {
    self.raw = raw
    name = raw["name"]?.stringValue ?? ""
    source = raw["source"]?.stringValue ?? fallbackSource
    id = raw["id"]?.stringValue ?? raw["name"]?.stringValue ?? ""
  }
}
```

- [x] **Step 2: 写失败测试**

`LxMusicTests/OnlineSourceCacheTests.swift`：

```swift
import XCTest
@testable import LxMusic

final class OnlineSourceCacheTests: XCTestCase {
  func testStoresAndReadsValue() {
    let cache = OnlineSourceCache(ttl: 60)
    cache.set("value", for: "key")
    XCTAssertEqual(cache.value(for: "key"), "value")
  }

  func testExpiresAfterTTL() {
    let cache = OnlineSourceCache(ttl: 0.05)
    cache.set("value", for: "key")
    let expectation = expectation(description: "expired")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { expectation.fulfill() }
    wait(for: [expectation], timeout: 1)
    XCTAssertNil(cache.value(for: "key"))
  }
}
```

`LxMusicTests/OnlineSourceServiceTests.swift`：

```swift
import XCTest
@testable import LxMusic

private final class FakeCaller: MusicSDKCalling {
  private(set) var calls: [(String, String, String, [Any])] = []
  var handler: (String, String, String) throws -> String

  init(handler: @escaping (String, String, String) throws -> String) {
    self.handler = handler
  }

  func call(source: String, module: String, method: String, arguments: [Any]) async throws -> String {
    calls.append((source, module, method, arguments))
    return try handler(source, module, method)
  }
}

private func envelope(_ result: String) -> String {
  #"{"ok":true,"result":\#(result)}"#
}

final class OnlineSourceServiceTests: XCTestCase {
  func testSearchParsesSongsAndPaging() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "musicSearch")
      XCTAssertEqual(method, "search")
      return envelope(#"{"list":[{"songmid":"1","name":"A","singer":"B","source":"tx","interval":"03:00","albumName":"C","img":"https://i/1.jpg"}],"allPage":3,"total":90,"limit":30,"source":"tx"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.search(source: "tx", text: "周杰伦", page: 1, limit: 30)
    XCTAssertEqual(result.list.count, 1)
    XCTAssertEqual(result.list.first?.name, "A")
    XCTAssertEqual(result.list.first?.albumName, "C")
    XCTAssertEqual(result.allPage, 3)
    XCTAssertEqual(result.total, 90)
    XCTAssertEqual(result.source, "tx")
    XCTAssertEqual(caller.calls.first?.3[0] as? String, "周杰伦")
  }

  func testSearchUsesCache() async throws {
    var count = 0
    let caller = FakeCaller { _, _, _ in
      count += 1
      return envelope(#"{"list":[],"allPage":1,"total":0,"limit":30,"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    _ = try await service.search(source: "kw", text: "a", page: 1, limit: 30)
    _ = try await service.search(source: "kw", text: "a", page: 1, limit: 30)
    XCTAssertEqual(count, 1)
  }

  func testTipSearchUsesKW() async throws {
    let caller = FakeCaller { source, module, method in
      XCTAssertEqual(source, "kw")
      XCTAssertEqual(module, "tipSearch")
      XCTAssertEqual(method, "search")
      return envelope(#"["a","b"]"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    XCTAssertEqual(try await service.tipSearch(keyword: "x"), ["a", "b"])
  }

  func testHotSearchParsesList() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "hotSearch")
      XCTAssertEqual(method, "getList")
      return envelope(#"{"source":"kw","list":["x","y"]}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    XCTAssertEqual(try await service.hotSearch(source: "kw"), ["x", "y"])
  }

  func testBoardsParse() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "leaderboard")
      XCTAssertEqual(method, "getBoards")
      return envelope(#"{"list":[{"id":"16","name":"热歌榜","bangid":"16"}],"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.boards(source: "kw")
    XCTAssertEqual(result.list.first?.bangid, "16")
    XCTAssertEqual(result.list.first?.name, "热歌榜")
  }

  func testBoardSongsComputesAllPage() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "leaderboard")
      XCTAssertEqual(method, "getList")
      return envelope(#"{"list":[{"songmid":"9","name":"S","singer":"G","source":"kw"}],"total":120,"limit":30,"page":2,"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.boardSongs(source: "kw", bangid: "16", page: 2)
    XCTAssertEqual(result.allPage, 4)
    XCTAssertEqual(result.list.first?.id, "9")
  }

  func testSongListSearchParsesLists() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "songList")
      XCTAssertEqual(method, "search")
      return envelope(#"{"list":[{"id":"l1","name":"歌单","author":"up","img":"https://i/l.jpg","total":12,"play_count":"3.1万","source":"tx"}],"limit":20,"total":40,"source":"tx"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.songListSearch(source: "tx", text: "华语", page: 1, limit: 20)
    XCTAssertEqual(result.list.first?.name, "歌单")
    XCTAssertEqual(result.list.first?.playCount, "3.1万")
    XCTAssertEqual(result.allPage, 2)
  }

  func testSongListDetailParsesSongs() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "songList")
      XCTAssertEqual(method, "getListDetail")
      return envelope(#"{"list":[{"songmid":"7","name":"D","singer":"E","source":"wy"}],"total":1,"limit":1000,"page":1,"source":"wy"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let result = try await service.songListDetail(source: "wy", id: "l1", page: 1)
    XCTAssertEqual(result.list.first?.id, "7")
  }

  func testSongListTagsFlattensGroups() async throws {
    let caller = FakeCaller { _, module, method in
      XCTAssertEqual(module, "songList")
      XCTAssertEqual(method, "getTags")
      return envelope(#"{"tags":[{"name":"语种","list":[{"id":"1","name":"华语"},{"id":"2","name":"欧美"}]},{"id":"9","name":"其它"}],"hotTag":[],"source":"kw"}"#)
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    let tags = try await service.songListTags(source: "kw")
    XCTAssertEqual(tags.map(\.name), ["华语", "欧美", "其它"])
  }

  func testJavascriptErrorPropagates() async throws {
    let caller = FakeCaller { _, _, _ in
      #"{"ok":false,"error":"boom"}"#
    }
    let service = OnlineSourceService(runtime: caller, cache: OnlineSourceCache(ttl: 60))
    do {
      _ = try await service.hotSearch(source: "kw")
      XCTFail("expected error")
    } catch OnlineSourceError.javascript(let message) {
      XCTAssertEqual(message, "boom")
    }
  }
}
```

- [x] **Step 3: 运行测试确认失败**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/OnlineSourceServiceTests \
  -only-testing:LxMusicTests/OnlineSourceCacheTests
```

Expected: 编译失败，`OnlineSourceService` / `OnlineSourceCache` 不存在。

- [x] **Step 4: 实现 `OnlineSourceCache.swift`**

```swift
import Foundation

final class OnlineSourceCache {
  private struct Entry {
    let value: String
    let createdAt: Date
  }

  private let ttl: TimeInterval
  private let lock = NSLock()
  private var storage: [String: Entry] = [:]

  init(ttl: TimeInterval = 300) {
    self.ttl = ttl
  }

  func value(for key: String) -> String? {
    lock.lock()
    defer { lock.unlock() }
    guard let entry = storage[key] else { return nil }
    guard Date().timeIntervalSince(entry.createdAt) < ttl else {
      storage.removeValue(forKey: key)
      return nil
    }
    return entry.value
  }

  func set(_ value: String, for key: String) {
    lock.lock()
    defer { lock.unlock() }
    storage[key] = Entry(value: value, createdAt: Date())
  }

  func removeAll() {
    lock.lock()
    defer { lock.unlock() }
    storage.removeAll()
  }
}
```

- [x] **Step 5: 实现 `OnlineSourceService.swift`**

```swift
import Foundation

enum OnlineSourceError: LocalizedError, Equatable {
  case javascript(String)
  case invalidResponse

  var errorDescription: String? {
    switch self {
    case .javascript(let message):
      return "在线源返回错误：\(message)"
    case .invalidResponse:
      return "在线源返回了无法解析的数据"
    }
  }
}

final class OnlineSourceService {
  private struct Envelope: Decodable {
    let ok: Bool
    let result: JSONValue?
    let error: String?
  }

  private let runtime: MusicSDKCalling
  private let cache: OnlineSourceCache

  init(runtime: MusicSDKCalling, cache: OnlineSourceCache) {
    self.runtime = runtime
    self.cache = cache
  }

  func search(source: String, text: String, page: Int, limit: Int = 30) async throws -> OnlineSearchResult {
    let value = try await invoke(
      cacheKey: "search|\(source)|\(page)|\(limit)|\(text)",
      source: source,
      module: "musicSearch",
      method: "search",
      arguments: [text, page, limit]
    )
    let object = try objectValue(value)
    let songs = songs(from: object["list"], source: source)
    return OnlineSearchResult(
      list: songs,
      allPage: object["allPage"]?.intValue ?? 1,
      total: object["total"]?.intValue ?? songs.count,
      limit: object["limit"]?.intValue ?? limit,
      source: object["source"]?.stringValue ?? source
    )
  }

  func tipSearch(keyword: String) async throws -> [String] {
    let value = try await invoke(
      cacheKey: "tip|\(keyword)",
      source: "kw",
      module: "tipSearch",
      method: "search",
      arguments: [keyword]
    )
    return value.arrayValue?.compactMap(\.stringValue) ?? []
  }

  func hotSearch(source: String) async throws -> [String] {
    let value = try await invoke(
      cacheKey: "hot|\(source)",
      source: source,
      module: "hotSearch",
      method: "getList",
      arguments: []
    )
    let object = try objectValue(value)
    return object["list"]?.arrayValue?.compactMap(\.stringValue) ?? []
  }

  func boards(source: String) async throws -> OnlineBoardListResult {
    let value = try await invoke(
      cacheKey: "boards|\(source)",
      source: source,
      module: "leaderboard",
      method: "getBoards",
      arguments: []
    )
    if let array = value.arrayValue {
      return OnlineBoardListResult(
        list: array.map { OnlineBoard(raw: $0.objectValue ?? [:], fallbackSource: source) },
        source: source
      )
    }
    let object = try objectValue(value)
    return OnlineBoardListResult(
      list: (object["list"]?.arrayValue ?? []).map {
        OnlineBoard(raw: $0.objectValue ?? [:], fallbackSource: source)
      },
      source: object["source"]?.stringValue ?? source
    )
  }

  func boardSongs(source: String, bangid: String, page: Int, limit: Int = 30) async throws -> OnlineSearchResult {
    let value = try await invoke(
      cacheKey: "board|\(source)|\(bangid)|\(page)",
      source: source,
      module: "leaderboard",
      method: "getList",
      arguments: [bangid, page]
    )
    return try searchResult(from: value, source: source, fallbackLimit: limit)
  }

  func songListSearch(source: String, text: String, page: Int, limit: Int = 20) async throws -> OnlineSongListResult {
    let value = try await invoke(
      cacheKey: "songlist-search|\(source)|\(page)|\(limit)|\(text)",
      source: source,
      module: "songList",
      method: "search",
      arguments: [text, page, limit]
    )
    let object = try objectValue(value)
    let lists = (object["list"]?.arrayValue ?? []).map {
      OnlineSongList(raw: $0.objectValue ?? [:], fallbackSource: source)
    }
    let total = object["total"]?.intValue ?? lists.count
    let effectiveLimit = object["limit"]?.intValue ?? limit
    return OnlineSongListResult(
      list: lists,
      allPage: max(1, Int(ceil(Double(total) / Double(max(effectiveLimit, 1))))),
      total: total,
      limit: effectiveLimit,
      source: object["source"]?.stringValue ?? source
    )
  }

  func songListTags(source: String) async throws -> [OnlineTag] {
    let value = try await invoke(
      cacheKey: "songlist-tags|\(source)",
      source: source,
      module: "songList",
      method: "getTags",
      arguments: []
    )
    let object = try objectValue(value)
    var tags: [OnlineTag] = []
    for group in object["tags"]?.arrayValue ?? [] {
      let groupObject = group.objectValue ?? [:]
      if let children = groupObject["list"]?.arrayValue, !children.isEmpty {
        tags += children.map {
          OnlineTag(raw: $0.objectValue ?? [:], fallbackSource: source)
        }
      } else {
        tags.append(OnlineTag(raw: groupObject, fallbackSource: source))
      }
    }
    return tags
  }

  func songListByTag(
    source: String,
    sortId: String,
    tagId: String,
    page: Int,
    limit: Int = 20
  ) async throws -> OnlineSongListResult {
    let value = try await invoke(
      cacheKey: "songlist-tag|\(source)|\(sortId)|\(tagId)|\(page)",
      source: source,
      module: "songList",
      method: "getList",
      arguments: [sortId, tagId, page]
    )
    let object = try objectValue(value)
    let lists = (object["list"]?.arrayValue ?? []).map {
      OnlineSongList(raw: $0.objectValue ?? [:], fallbackSource: source)
    }
    let total = object["total"]?.intValue ?? lists.count
    let effectiveLimit = object["limit"]?.intValue ?? limit
    return OnlineSongListResult(
      list: lists,
      allPage: max(1, Int(ceil(Double(total) / Double(max(effectiveLimit, 1))))),
      total: total,
      limit: effectiveLimit,
      source: object["source"]?.stringValue ?? source
    )
  }

  func songListDetail(source: String, id: String, page: Int, limit: Int = 1000) async throws -> OnlineSearchResult {
    let value = try await invoke(
      cacheKey: "songlist-detail|\(source)|\(id)|\(page)",
      source: source,
      module: "songList",
      method: "getListDetail",
      arguments: [id, page]
    )
    return try searchResult(from: value, source: source, fallbackLimit: limit)
  }

  private func searchResult(from value: JSONValue, source: String, fallbackLimit: Int) throws -> OnlineSearchResult {
    let object = try objectValue(value)
    let songs = songs(from: object["list"], source: source)
    let total = object["total"]?.intValue ?? songs.count
    let limit = object["limit"]?.intValue ?? fallbackLimit
    let allPage = object["allPage"]?.intValue
      ?? max(1, Int(ceil(Double(total) / Double(max(limit, 1)))))
    return OnlineSearchResult(
      list: songs,
      allPage: allPage,
      total: total,
      limit: limit,
      source: object["source"]?.stringValue ?? source
    )
  }

  private func songs(from value: JSONValue?, source: String) -> [OnlineSong] {
    (value?.arrayValue ?? []).map {
      OnlineSong(raw: $0.objectValue ?? [:], fallbackSource: source)
    }
  }

  private func objectValue(_ value: JSONValue) throws -> [String: JSONValue] {
    guard let object = value.objectValue else { throw OnlineSourceError.invalidResponse }
    return object
  }

  private func invoke(
    cacheKey: String,
    source: String,
    module: String,
    method: String,
    arguments: [Any]
  ) async throws -> JSONValue {
    let json: String
    if let cached = cache.value(for: cacheKey) {
      json = cached
    } else {
      json = try await runtime.call(
        source: source,
        module: module,
        method: method,
        arguments: arguments
      )
      cache.set(json, for: cacheKey)
    }

    let envelope = try JSONDecoder().decode(Envelope.self, from: Data(json.utf8))
    guard envelope.ok else {
      throw OnlineSourceError.javascript(envelope.error ?? "unknown")
    }
    return envelope.result ?? .null
  }
}
```

- [x] **Step 6: 运行测试确认通过**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/OnlineSourceServiceTests \
  -only-testing:LxMusicTests/OnlineSourceCacheTests
```

Expected: 11 个测试全部通过。

- [x] **Step 7: 提交**

```bash
git add LxMusic/Core/OnlineSources/MusicSDKRuntime.swift \
  LxMusic/Core/OnlineSources/OnlineModels.swift \
  LxMusic/Core/OnlineSources/OnlineSourceService.swift \
  LxMusic/Core/OnlineSources/OnlineSourceCache.swift \
  LxMusicTests/OnlineSourceServiceTests.swift LxMusicTests/OnlineSourceCacheTests.swift
git commit -m "feat: add online source service with memory cache"
```

### Task 6: 拆分音源管理器

**Files:**
- Create: `LxMusic/Core/SourceEngine/ScriptSourceManager.swift`
- Modify: `LxMusic/Core/SourceEngine/SourceModels.swift`（增加 `sourceUnsupported`）
- Modify: `LxMusic/App/AppContainer.swift`
- Modify: `LxMusic/App/RootView.swift`
- Modify: `LxMusic/Features/Library/LibraryViewModel.swift`
- Modify: `LxMusic/Features/Settings/SettingsView.swift`
- Test: `LxMusicTests/ScriptSourceManagerTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/ScriptSourceManagerTests.swift`：

```swift
import XCTest
@testable import LxMusic

@MainActor
final class ScriptSourceManagerTests: XCTestCase {
  private var preload: String {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("LxMusic/Resources/user-api-preload.js")
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
  }

  private let script = """
  const { EVENT_NAMES, on, send } = globalThis.lx
  on(EVENT_NAMES.request, ({ action }) => {
    if (action !== 'musicUrl') throw new Error('unsupported action')
    return 'https://cdn.example.com/song.mp3'
  })
  send(EVENT_NAMES.inited, {
    sources: {
      kw: { type: 'music', actions: ['musicUrl'], qualitys: ['128k', '320k'] }
    }
  })
  """

  private func makeManager() throws -> ScriptSourceManager {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let store = ScriptStore(directory: directory)
    try store.installBundledDefault(script, name: "测试音源")
    return ScriptSourceManager(
      scriptStore: store,
      httpClient: HTTPClient(),
      preloadScript: preload,
      bundledScript: nil
    )
  }

  func testLoadExposesCapabilities() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    XCTAssertNil(manager.scriptError)
    XCTAssertEqual(manager.scriptName, "测试音源")
    XCTAssertTrue(manager.supports("kw"))
    XCTAssertFalse(manager.supports("tx"))
    XCTAssertEqual(manager.quality(for: "kw"), "128k")
  }

  func testMusicURL() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(
      id: "1", name: "song", singer: "artist", source: "kw",
      meta: ["songmid": .string("1")]
    )
    let url = try await manager.musicURL(for: song)
    XCTAssertEqual(url.absoluteString, "https://cdn.example.com/song.mp3")
  }

  func testMusicURLBeforeLoadFails() async throws {
    let manager = try makeManager()
    let song = MusicInfo(id: "1", name: "song", singer: "artist", source: "kw")
    do {
      _ = try await manager.musicURL(for: song)
      XCTFail("expected failure")
    } catch {
      XCTAssertNotNil(error as? SourceRuntimeError)
    }
  }

  func testUnsupportedSourceFails() async throws {
    let manager = try makeManager()
    await manager.loadScript()
    let song = MusicInfo(id: "1", name: "song", singer: "artist", source: "tx")
    do {
      _ = try await manager.musicURL(for: song)
      XCTFail("expected failure")
    } catch {
      XCTAssertEqual(error as? SourceRuntimeError, .sourceUnsupported("tx"))
    }
  }
}
```

- [x] **Step 2: 运行测试确认失败**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/ScriptSourceManagerTests
```

Expected: 编译失败，`ScriptSourceManager` 不存在。

- [x] **Step 3: 增加 `sourceUnsupported` 错误**

在 `SourceModels.swift` 的 `SourceRuntimeError` 中增加：

```swift
  case sourceUnsupported(String)
```

并在 `errorDescription` 的 `switch` 中增加：

```swift
    case .sourceUnsupported(let source):
      return "当前音源不支持 \(source)"
```

- [x] **Step 4: 实现 `ScriptSourceManager.swift`**

```swift
import Foundation

@MainActor
final class ScriptSourceManager: ObservableObject {
  @Published private(set) var scriptName = "未加载"
  @Published private(set) var scriptError: String?
  @Published private(set) var initInfo: InitInfo?

  private let scriptStore: ScriptStore
  private let httpClient: HTTPRequesting
  private let preloadScript: String
  private let bundledScript: String?
  private var runtime: SourceRuntime?

  init(
    scriptStore: ScriptStore,
    httpClient: HTTPRequesting,
    preloadScript: String,
    bundledScript: String?
  ) {
    self.scriptStore = scriptStore
    self.httpClient = httpClient
    self.preloadScript = preloadScript
    self.bundledScript = bundledScript
  }

  var isLoaded: Bool { initInfo != nil }

  func loadScript() async {
    do {
      let loaded: (meta: ScriptMeta, script: String)
      if let current = try scriptStore.loadCurrentScript() {
        loaded = current
      } else if let bundled = bundledScript {
        let meta = try scriptStore.installBundledDefault(bundled, name: "内置音源")
        loaded = (meta, bundled)
      } else {
        throw SourceRuntimeError.preloadMissing
      }

      let runtime = SourceRuntime(http: httpClient)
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
      runtime = nil
      initInfo = nil
      scriptName = "加载失败"
      scriptError = error.localizedDescription
    }
  }

  func supports(_ source: String) -> Bool {
    initInfo?.sources[source] != nil
  }

  func quality(for source: String) -> String? {
    guard let qualities = initInfo?.sources[source]?.qualitys,
          !qualities.isEmpty else {
      return nil
    }
    return qualities.contains("128k") ? "128k" : qualities[0]
  }

  func musicURL(for song: MusicInfo) async throws -> URL {
    guard let runtime, let info = initInfo else {
      throw SourceRuntimeError.initFailed("音源尚未加载")
    }
    guard info.sources[song.source] != nil else {
      throw SourceRuntimeError.sourceUnsupported(song.source)
    }
    guard let quality = quality(for: song.source) else {
      throw SourceRuntimeError.initFailed("音源未提供可用音质")
    }
    return try await runtime.musicURL(
      source: song.source,
      musicInfo: song,
      quality: quality
    )
  }
}
```

- [x] **Step 5: 更新 `AppContainer.swift`、`RootView.swift`、`LibraryViewModel.swift`、`SettingsView.swift`**

`AppContainer.swift` 完整替换为：

```swift
import Foundation

@MainActor
final class AppContainer: ObservableObject {
  let scriptStore = ScriptStore()
  let player = PlayerEngine()
  let httpClient = HTTPClient()
  let sourceManager: ScriptSourceManager

  init() {
    sourceManager = ScriptSourceManager(
      scriptStore: scriptStore,
      httpClient: httpClient,
      preloadScript: Self.loadPreloadScript(),
      bundledScript: Self.loadBundledDefaultScript()
    )
  }

  func loadSongs() -> [MusicInfo] {
    guard let url = Bundle.main.url(forResource: "sample_songs", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let songs = try? JSONDecoder().decode([MusicInfo].self, from: data) else {
      return []
    }
    return songs
  }

  static func loadPreloadScript() -> String {
    guard let url = Bundle.main.url(forResource: "user-api-preload", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      return ""
    }
    return script
  }

  static func loadBundledDefaultScript() -> String? {
    guard let url = Bundle.main.url(forResource: "default-source", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      return nil
    }
    return script
  }
}
```

`RootView.swift` 中 `SettingsView` 调用改为：

```swift
NavigationLink(destination: SettingsView(
  container: container,
  sourceManager: container.sourceManager
)) {
  Image(systemName: "gearshape")
}
```

`LibraryViewModel.swift` 完整替换为：

```swift
import Foundation

@MainActor
final class LibraryViewModel: ObservableObject {
  @Published private(set) var songs: [MusicInfo] = []
  @Published private(set) var loadingSongID: String?
  @Published var errorMessage: String?

  private let container: AppContainer
  private let sourceManager: ScriptSourceManager

  init(container: AppContainer) {
    self.container = container
    self.sourceManager = container.sourceManager
    self.songs = container.loadSongs()
    container.player.onNext = { [weak self] in self?.playNext() }
    container.player.onPrevious = { [weak self] in self?.playPrevious() }
  }

  func loadScript() async {
    await sourceManager.loadScript()
  }

  func play(_ song: MusicInfo) async {
    guard sourceManager.isLoaded else {
      errorMessage = "请先加载音源脚本"
      return
    }
    loadingSongID = song.id
    errorMessage = nil
    do {
      let url = try await sourceManager.musicURL(for: song)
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

`SettingsView.swift` 中把 `@ObservedObject var library: LibraryViewModel` 替换为：

```swift
  @ObservedObject var sourceManager: ScriptSourceManager
```

其余 `library.scriptName` → `sourceManager.scriptName`、`library.scriptError` → `sourceManager.scriptError`、`Task { await library.loadScript() }` → `Task { await sourceManager.loadScript() }`。

- [x] **Step 6: 运行测试确认通过**

```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14'
```

Expected: 全部测试通过（含既有 30+ 测试）。

- [x] **Step 7: 提交**

```bash
git add LxMusic/Core/SourceEngine/ScriptSourceManager.swift \
  LxMusic/Core/SourceEngine/SourceModels.swift LxMusic/App/AppContainer.swift \
  LxMusic/App/RootView.swift LxMusic/Features/Library/LibraryViewModel.swift \
  LxMusic/Features/Settings/SettingsView.swift LxMusicTests/ScriptSourceManagerTests.swift
git commit -m "refactor: extract script source manager from library view model"
```

### Task 7: 全局播放队列

**Files:**
- Create: `LxMusic/Core/Playback/PlaybackController.swift`
- Modify: `LxMusic/App/AppContainer.swift`
- Modify: `LxMusic/App/RootView.swift`
- Modify: `LxMusic/Features/Library/LibraryView.swift`
- Delete: `LxMusic/Features/Library/LibraryViewModel.swift`
- Test: `LxMusicTests/PlaybackControllerTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/PlaybackControllerTests.swift`：

```swift
import XCTest
@testable import LxMusic

@MainActor
private final class FakePlayer: AudioPlaying {
  var current: MusicInfo?
  var state = PlaybackState()
  var errorMessage: String?
  var onNext: (() -> Void)?
  var onPrevious: (() -> Void)?
  var played: [(MusicInfo, URL)] = []

  func play(_ music: MusicInfo, url: URL) {
    current = music
    played.append((music, url))
  }
  func play() { state.isPlaying = true }
  func pause() { state.isPlaying = false }
  func toggle() { state.isPlaying.toggle() }
  func seek(to time: Double) { state.currentTime = time }
}

@MainActor
private final class FakeSource: SourceURLProviding {
  var isLoaded = true
  var error: Error?
  var requested: [MusicInfo] = []

  func musicURL(for song: MusicInfo) async throws -> URL {
    requested.append(song)
    if let error { throw error }
    return URL(string: "https://cdn.test/\(song.id).mp3")!
  }
}

@MainActor
final class PlaybackControllerTests: XCTestCase {
  private func song(_ id: String) -> MusicInfo {
    MusicInfo(id: id, name: "song-\(id)", singer: "artist", source: "kw")
  }

  private func waitUntil(
    timeout: TimeInterval = 1,
    _ condition: @escaping () -> Bool
  ) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
      try? await Task.sleep(nanoseconds: 10_000_000)
    }
  }

  func testPlayQueueLoadsStartingSong() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    let queue = [song("a"), song("b"), song("c")]

    controller.play(queue: queue, startingAt: 1)
    await waitUntil { player.played.count == 1 }

    XCTAssertEqual(controller.queue.map(\.id), ["a", "b", "c"])
    XCTAssertEqual(controller.currentIndex, 1)
    XCTAssertEqual(player.played.first?.0.id, "b")
    XCTAssertEqual(player.played.first?.1.absoluteString, "https://cdn.test/b.mp3")
    XCTAssertNil(controller.errorMessage)
  }

  func testNextWrapsAround() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b")], startingAt: 1)
    await waitUntil { player.played.count == 1 }

    controller.playNext()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.currentIndex, 0)
    XCTAssertEqual(player.played.last?.0.id, "a")
  }

  func testPreviousWrapsAround() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    controller.playPrevious()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.currentIndex, 1)
    XCTAssertEqual(player.played.last?.0.id, "b")
  }

  func testPlayerCallbackAdvancesQueue() async {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [song("a"), song("b")], startingAt: 0)
    await waitUntil { player.played.count == 1 }

    player.onNext?()
    await waitUntil { player.played.count == 2 }
    XCTAssertEqual(controller.currentIndex, 1)
  }

  func testLoadFailureSetsError() async {
    let player = FakePlayer()
    let source = FakeSource()
    source.error = SourceRuntimeError.initFailed("boom")
    let controller = PlaybackController(player: player, sources: source)

    controller.play(queue: [song("a")], startingAt: 0)
    await waitUntil { controller.errorMessage != nil }

    XCTAssertEqual(controller.errorMessage, "音源脚本初始化失败：boom")
    XCTAssertTrue(player.played.isEmpty)
    XCTAssertEqual(controller.currentIndex, 0)
  }

  func testEmptyQueueDoesNothing() {
    let player = FakePlayer()
    let source = FakeSource()
    let controller = PlaybackController(player: player, sources: source)
    controller.play(queue: [], startingAt: 0)
    XCTAssertNil(controller.currentIndex)
    XCTAssertTrue(controller.queue.isEmpty)
  }
}
```

- [x] **Step 2: 运行测试确认失败**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/PlaybackControllerTests
```

Expected: 编译失败，`PlaybackController` / `AudioPlaying` / `SourceURLProviding` 不存在。

- [x] **Step 3: 实现 `PlaybackController.swift`**

```swift
import Foundation

@MainActor
protocol AudioPlaying: AnyObject {
  var current: MusicInfo? { get }
  var state: PlaybackState { get }
  var errorMessage: String? { get }
  var onNext: (() -> Void)? { get set }
  var onPrevious: (() -> Void)? { get set }

  func play(_ music: MusicInfo, url: URL)
  func play()
  func pause()
  func toggle()
  func seek(to time: Double)
}

extension PlayerEngine: AudioPlaying {}

@MainActor
protocol SourceURLProviding: AnyObject {
  var isLoaded: Bool { get }
  func musicURL(for song: MusicInfo) async throws -> URL
}

extension ScriptSourceManager: SourceURLProviding {}

@MainActor
final class PlaybackController: ObservableObject {
  @Published private(set) var queue: [MusicInfo] = []
  @Published private(set) var currentIndex: Int?
  @Published private(set) var loadingSongID: String?
  @Published var errorMessage: String?

  private let player: AudioPlaying
  private let sources: SourceURLProviding
  private var loadTask: Task<Void, Never>?

  init(player: AudioPlaying, sources: SourceURLProviding) {
    self.player = player
    self.sources = sources
    player.onNext = { [weak self] in self?.playNext() }
    player.onPrevious = { [weak self] in self?.playPrevious() }
  }

  var current: MusicInfo? {
    guard let currentIndex, queue.indices.contains(currentIndex) else { return nil }
    return queue[currentIndex]
  }

  func play(queue: [MusicInfo], startingAt index: Int) {
    guard !queue.isEmpty else { return }
    self.queue = queue
    currentIndex = min(max(index, 0), queue.count - 1)
    loadAndPlayCurrent()
  }

  func play(_ song: MusicInfo) {
    play(queue: [song], startingAt: 0)
  }

  func playNext() {
    guard !queue.isEmpty else { return }
    currentIndex = ((currentIndex ?? -1) + 1) % queue.count
    loadAndPlayCurrent()
  }

  func playPrevious() {
    guard !queue.isEmpty else { return }
    currentIndex = ((currentIndex ?? 0) - 1 + queue.count) % queue.count
    loadAndPlayCurrent()
  }

  private func loadAndPlayCurrent() {
    guard let currentIndex, queue.indices.contains(currentIndex) else { return }
    let song = queue[currentIndex]
    loadTask?.cancel()
    loadingSongID = song.id
    errorMessage = nil

    loadTask = Task { [weak self] in
      guard let self else { return }
      do {
        let url = try await sources.musicURL(for: song)
        guard !Task.isCancelled else { return }
        player.play(song, url: url)
      } catch {
        guard !Task.isCancelled else { return }
        errorMessage = error.localizedDescription
      }
      if !Task.isCancelled {
        loadingSongID = nil
      }
    }
  }
}
```

- [x] **Step 4: 接入 `AppContainer` 并重写 `RootView`、`LibraryView`**

`AppContainer.swift` 中在 `sourceManager` 之后追加：

```swift
  lazy var playback = PlaybackController(player: player, sources: sourceManager)
```

`RootView.swift` 完整替换为：

```swift
import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @StateObject private var playback: PlaybackController

  init(container: AppContainer) {
    self.container = container
    _playback = StateObject(
      wrappedValue: PlaybackController(
        player: container.player,
        sources: container.sourceManager
      )
    )
  }

  var body: some View {
    NavigationView {
      LibraryView(container: container, playback: playback)
        .navigationTitle("歌单")
        .toolbar {
          NavigationLink(destination: SettingsView(
            container: container,
            sourceManager: container.sourceManager
          )) {
            Image(systemName: "gearshape")
          }
        }
    }
    .safeAreaInset(edge: .bottom) {
      MiniPlayerView(player: container.player)
    }
    .task {
      await container.sourceManager.loadScript()
    }
  }
}
```

`LibraryView.swift` 完整替换为：

```swift
import SwiftUI

struct LibraryView: View {
  @ObservedObject var container: AppContainer
  @ObservedObject var playback: PlaybackController
  private let songs: [MusicInfo]

  init(container: AppContainer, playback: PlaybackController) {
    self.container = container
    self.playback = playback
    self.songs = container.loadSongs()
  }

  var body: some View {
    List(songs) { song in
      Button {
        let index = songs.firstIndex(of: song) ?? 0
        playback.play(queue: songs, startingAt: index)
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
          if playback.loadingSongID == song.id {
            ProgressView()
          }
        }
      }
    }
    .alert("出错了", isPresented: Binding(
      get: { playback.errorMessage != nil },
      set: { if !$0 { playback.errorMessage = nil } }
    )) {
      Button("好", role: .cancel) {}
    } message: {
      Text(playback.errorMessage ?? "")
    }
  }
}
```

删除旧文件：

```bash
git rm LxMusic/Features/Library/LibraryViewModel.swift
```

- [x] **Step 5: 运行测试确认通过**

```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14'
```

Expected: 全部测试通过。

- [x] **Step 6: 提交**

```bash
git add LxMusic/Core/Playback/PlaybackController.swift LxMusic/App/AppContainer.swift \
  LxMusic/App/RootView.swift LxMusic/Features/Library/LibraryView.swift \
  LxMusicTests/PlaybackControllerTests.swift
git commit -m "feat: add global playback queue controller"
```

### Task 8: 搜索历史、搜索视图模型与搜索页

**Files:**
- Create: `LxMusic/Features/Search/SearchHistoryStore.swift`
- Create: `LxMusic/Features/Search/SearchViewModel.swift`
- Create: `LxMusic/Features/Search/SearchView.swift`
- Modify: `LxMusic/Core/OnlineSources/OnlineSourceService.swift`（增加查询协议）
- Test: `LxMusicTests/SearchViewModelTests.swift`

**行为约定：**

- 平台选择：`全部 / 酷我 / 酷狗 / QQ / 网易 / 咪咕`；`全部` 并行请求 5 源第一页并合并，不支持分页。
- 单平台支持分页（`loadMore`）。
- 联想仅酷我；输入 300ms 防抖；空关键字清空联想。
- 搜索历史：UserDefaults 存储，去重、最新在前、上限 20。
- 模式：歌曲 / 歌单；歌单模式调用 `songList.search`，点击进入歌单详情（Task 9）。

- [x] **Step 1: 增加查询协议**

在 `OnlineSourceService.swift` 末尾追加：

```swift
protocol OnlineSearching {
  func search(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSearchResult
  func tipSearch(keyword: String) async throws -> [String]
  func hotSearch(source: String) async throws -> [String]
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult
}

protocol OnlineBoardProviding {
  func boards(source: String) async throws -> OnlineBoardListResult
  func boardSongs(source: String, bangid: String, page: Int, limit: Int) async throws -> OnlineSearchResult
}

protocol OnlineSongListProviding {
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult
  func songListTags(source: String) async throws -> [OnlineTag]
  func songListByTag(
    source: String, sortId: String, tagId: String, page: Int, limit: Int
  ) async throws -> OnlineSongListResult
  func songListDetail(source: String, id: String, page: Int, limit: Int) async throws -> OnlineSearchResult
}

extension OnlineSourceService: OnlineSearching, OnlineBoardProviding, OnlineSongListProviding {}
```

- [x] **Step 2: 写失败测试**

`LxMusicTests/SearchViewModelTests.swift`：

```swift
import XCTest
@testable import LxMusic

private final class FakeSearchService: OnlineSearching {
  var searchHandler: (String, String, Int) async throws -> OnlineSearchResult
  var tipHandler: (String) async throws -> [String]
  var hotHandler: (String) async throws -> [String]
  var songListHandler: (String, String, Int) async throws -> OnlineSongListResult
  private(set) var searchedSources: [String] = []

  init() {
    searchHandler = { source, text, page in
      OnlineSearchResult(
        list: [OnlineSong(raw: [
          "songmid": .string("\(source)-\(page)"),
          "name": .string(text),
          "singer": .string("singer"),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 2,
        total: 60,
        limit: 30,
        source: source
      )
    }
    tipHandler = { _ in ["tip"] }
    hotHandler = { _ in ["hot"] }
    songListHandler = { source, text, page in
      OnlineSongListResult(
        list: [OnlineSongList(raw: [
          "id": .string("\(source)-list"),
          "name": .string(text),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 1,
        total: 1,
        limit: 20,
        source: source
      )
    }
  }

  func search(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSearchResult {
    searchedSources.append(source)
    return try await searchHandler(source, text, page)
  }
  func tipSearch(keyword: String) async throws -> [String] { try await tipHandler(keyword) }
  func hotSearch(source: String) async throws -> [String] { try await hotHandler(source) }
  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    try await songListHandler(source, text, page)
  }
}

@MainActor
final class SearchViewModelTests: XCTestCase {
  private func makeViewModel(
    service: FakeSearchService = FakeSearchService(),
    defaults: UserDefaults = UserDefaults(suiteName: UUID().uuidString)!
  ) -> SearchViewModel {
    SearchViewModel(
      service: service,
      historyStore: SearchHistoryStore(defaults: defaults),
      tipDebounce: 0.05
    )
  }

  func testSearchAllSourcesMergesResults() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.keyword = "test"
    await viewModel.search()

    XCTAssertEqual(viewModel.songs.count, 5)
    XCTAssertEqual(Set(viewModel.songs.map(\.source)), Set(["kw", "kg", "tx", "wy", "mg"]))
    XCTAssertEqual(viewModel.allPage, 1)
    XCTAssertTrue(viewModel.didSearch)
    XCTAssertEqual(viewModel.history.first, "test")
  }

  func testSearchSingleSourceSupportsPaging() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.source = "kw"
    viewModel.keyword = "test"
    await viewModel.search()
    XCTAssertEqual(viewModel.songs.count, 1)
    XCTAssertEqual(viewModel.allPage, 2)

    await viewModel.loadMore()
    XCTAssertEqual(viewModel.songs.count, 2)
    XCTAssertEqual(viewModel.page, 2)
    XCTAssertEqual(service.searchedSources, ["kw", "kw"])
  }

  func testSearchSongListMode() async {
    let viewModel = makeViewModel()
    viewModel.mode = .songList
    viewModel.source = "tx"
    viewModel.keyword = "华语"
    await viewModel.search()
    XCTAssertEqual(viewModel.songLists.first?.name, "华语")
    XCTAssertTrue(viewModel.songs.isEmpty)
  }

  func testSuggestionsOnlyForKWSingleMode() async {
    let viewModel = makeViewModel()
    viewModel.source = "kw"
    viewModel.keyword = "周"
    viewModel.requestSuggestions()
    try? await Task.sleep(nanoseconds: 120_000_000)
    XCTAssertEqual(viewModel.suggestions, ["tip"])

    viewModel.source = "all"
    viewModel.requestSuggestions()
    try? await Task.sleep(nanoseconds: 120_000_000)
    XCTAssertTrue(viewModel.suggestions.isEmpty)
  }

  func testHistoryDeduplicatesAndClears() async {
    let viewModel = makeViewModel()
    viewModel.keyword = "a"
    await viewModel.search()
    viewModel.keyword = "b"
    await viewModel.search()
    viewModel.keyword = "a"
    await viewModel.search()
    XCTAssertEqual(viewModel.history, ["a", "b"])

    viewModel.clearHistory()
    XCTAssertTrue(viewModel.history.isEmpty)
  }

  func testEmptyKeywordDoesNotSearch() async {
    let service = FakeSearchService()
    let viewModel = makeViewModel(service: service)
    viewModel.keyword = "   "
    await viewModel.search()
    XCTAssertTrue(viewModel.songs.isEmpty)
    XCTAssertTrue(service.searchedSources.isEmpty)
  }

  func testHotSearchLoadsOnInit() async {
    let viewModel = makeViewModel()
    await viewModel.loadInitial()
    XCTAssertEqual(viewModel.hotKeywords, ["hot"])
    XCTAssertEqual(viewModel.history, [])
  }
}
```

- [x] **Step 3: 运行测试确认失败**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/SearchViewModelTests
```

Expected: 编译失败，`SearchViewModel` / `SearchHistoryStore` 不存在。

- [x] **Step 4: 实现 `SearchHistoryStore.swift`**

```swift
import Foundation

final class SearchHistoryStore {
  private let key = "online.search.history"
  private let defaults: UserDefaults
  private let limit: Int

  init(defaults: UserDefaults = .standard, limit: Int = 20) {
    self.defaults = defaults
    self.limit = limit
  }

  func load() -> [String] {
    defaults.stringArray(forKey: key) ?? []
  }

  func add(_ keyword: String) {
    let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    var items = load().filter { $0 != trimmed }
    items.insert(trimmed, at: 0)
    if items.count > limit {
      items = Array(items.prefix(limit))
    }
    defaults.set(items, forKey: key)
  }

  func clear() {
    defaults.removeObject(forKey: key)
  }
}
```

- [x] **Step 5: 实现 `SearchViewModel.swift`**

```swift
import Foundation

@MainActor
final class SearchViewModel: ObservableObject {
  enum Mode: String, CaseIterable, Identifiable {
    case song = "歌曲"
    case songList = "歌单"
    var id: String { rawValue }
  }

  struct Platform: Identifiable, Equatable {
    let id: String
    let name: String
  }

  static let platforms: [Platform] = [
    Platform(id: "all", name: "全部"),
    Platform(id: "kw", name: "酷我"),
    Platform(id: "kg", name: "酷狗"),
    Platform(id: "tx", name: "QQ"),
    Platform(id: "wy", name: "网易"),
    Platform(id: "mg", name: "咪咕"),
  ]

  @Published var keyword = ""
  @Published var source = "all"
  @Published var mode: Mode = .song
  @Published private(set) var songs: [OnlineSong] = []
  @Published private(set) var songLists: [OnlineSongList] = []
  @Published private(set) var suggestions: [String] = []
  @Published private(set) var hotKeywords: [String] = []
  @Published private(set) var history: [String] = []
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var didSearch = false
  @Published var errorMessage: String?

  private let service: OnlineSearching
  private let historyStore: SearchHistoryStore
  private let tipDebounce: TimeInterval
  private var tipTask: Task<Void, Never>?

  init(
    service: OnlineSearching,
    historyStore: SearchHistoryStore = SearchHistoryStore(),
    tipDebounce: TimeInterval = 0.3
  ) {
    self.service = service
    self.historyStore = historyStore
    self.tipDebounce = tipDebounce
    history = historyStore.load()
  }

  func loadInitial() async {
    history = historyStore.load()
    do {
      hotKeywords = try await service.hotSearch(source: "kw")
    } catch {
      hotKeywords = []
    }
  }

  func requestSuggestions() {
    tipTask?.cancel()
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard source == "kw", mode == .song, !text.isEmpty else {
      suggestions = []
      return
    }
    tipTask = Task { [weak self] in
      guard let self else { return }
      try? await Task.sleep(nanoseconds: UInt64(tipDebounce * 1_000_000_000))
      guard !Task.isCancelled else { return }
      let items = (try? await service.tipSearch(keyword: text)) ?? []
      guard !Task.isCancelled else { return }
      suggestions = items
    }
  }

  func search() async {
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    keyword = text
    suggestions = []
    errorMessage = nil
    didSearch = true
    page = 1
    allPage = 1
    songs = []
    songLists = []
    historyStore.add(text)
    history = historyStore.load()

    switch mode {
    case .songList:
      await searchSongLists(text: text)
    case .song:
      isLoading = true
      if source == "all" {
        await searchAll(text: text)
      } else {
        do {
          let result = try await service.search(
            source: source, text: text, page: 1, limit: 30
          )
          songs = result.list
          allPage = result.allPage
        } catch {
          errorMessage = error.localizedDescription
        }
      }
      isLoading = false
    }
  }

  func loadMore() async {
    guard mode == .song, source != "all", page < allPage, !isLoadingMore else { return }
    let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = page + 1
      let result = try await service.search(
        source: source, text: text, page: next, limit: 30
      )
      songs += result.list
      page = next
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func selectKeyword(_ text: String) async {
    keyword = text
    suggestions = []
    await search()
  }

  func clearHistory() {
    historyStore.clear()
    history = []
  }

  private func searchAll(text: String) async {
    let platforms = Self.platforms.map(\.id).filter { $0 != "all" }
    let results = await withTaskGroup(
      of: (Int, Result<OnlineSearchResult, Error>).self
    ) { group in
      for (index, platform) in platforms.enumerated() {
        group.addTask { [service] in
          do {
            let result = try await service.search(
              source: platform, text: text, page: 1, limit: 30
            )
            return (index, .success(result))
          } catch {
            return (index, .failure(error))
          }
        }
      }
      var collected: [(Int, Result<OnlineSearchResult, Error>)] = []
      for await item in group {
        collected.append(item)
      }
      return collected.sorted { $0.0 < $1.0 }.map(\.1)
    }

    var merged: [OnlineSong] = []
    var firstError: Error?
    for result in results {
      switch result {
      case .success(let value):
        merged += value.list
      case .failure(let error):
        if firstError == nil { firstError = error }
      }
    }
    songs = merged
    allPage = 1
    if merged.isEmpty, let firstError {
      errorMessage = firstError.localizedDescription
    }
  }

  private func searchSongLists(text: String) async {
    isLoading = true
    defer { isLoading = false }
    let platforms = source == "all"
      ? Self.platforms.map(\.id).filter { $0 != "all" }
      : [source]

    var merged: [OnlineSongList] = []
    var firstError: Error?
    for platform in platforms {
      do {
        let result = try await service.songListSearch(
          source: platform, text: text, page: 1, limit: 20
        )
        merged += result.list
      } catch {
        if firstError == nil { firstError = error }
      }
    }
    songLists = merged
    allPage = 1
    if merged.isEmpty, let firstError {
      errorMessage = firstError.localizedDescription
    }
  }
}
```

- [x] **Step 6: 实现 `SearchView.swift`**

```swift
import SwiftUI

struct SearchView: View {
  @ObservedObject var viewModel: SearchViewModel
  @ObservedObject var playback: PlaybackController
  let songListService: OnlineSongListProviding

  var body: some View {
    List {
      Section {
        TextField("搜索歌曲、歌手、歌单", text: $viewModel.keyword)
          .textInputAutocapitalization(.never)
          .submitLabel(.search)
          .onChange(of: viewModel.keyword) { _ in
            viewModel.requestSuggestions()
          }
          .onSubmit {
            Task { await viewModel.search() }
          }
        HStack {
          Picker("平台", selection: $viewModel.source) {
            ForEach(SearchViewModel.platforms) { platform in
              Text(platform.name).tag(platform.id)
            }
          }
          .pickerStyle(.menu)
          Spacer()
          Picker("类型", selection: $viewModel.mode) {
            ForEach(SearchViewModel.Mode.allCases) { mode in
              Text(mode.rawValue).tag(mode)
            }
          }
          .pickerStyle(.segmented)
          .frame(width: 140)
        }
      }

      if !viewModel.suggestions.isEmpty {
        Section("联想") {
          ForEach(viewModel.suggestions, id: \.self) { item in
            Button(item) {
              Task { await viewModel.selectKeyword(item) }
            }
          }
        }
      }

      if !viewModel.didSearch {
        if !viewModel.history.isEmpty {
          Section {
            ForEach(viewModel.history, id: \.self) { item in
              Button(item) {
                Task { await viewModel.selectKeyword(item) }
              }
            }
            Button("清空历史", role: .destructive) {
              viewModel.clearHistory()
            }
          } header: {
            Text("搜索历史")
          }
        }
        if !viewModel.hotKeywords.isEmpty {
          Section("热搜") {
            ForEach(viewModel.hotKeywords, id: \.self) { item in
              Button(item) {
                Task { await viewModel.selectKeyword(item) }
              }
            }
          }
        }
      }

      if viewModel.mode == .song {
        Section {
          ForEach(Array(viewModel.songs.enumerated()), id: \.element.id) { index, song in
            Button {
              playback.play(
                queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
                startingAt: index
              )
            } label: {
              SongRow(
                title: song.name,
                subtitle: song.singer,
                source: song.source,
                isLoading: playback.loadingSongID == song.id
              )
            }
          }
          if viewModel.source != "all" && viewModel.page < viewModel.allPage {
            Button {
              Task { await viewModel.loadMore() }
            } label: {
              if viewModel.isLoadingMore {
                ProgressView()
              } else {
                Text("加载更多")
              }
            }
          }
        } header: {
          if viewModel.didSearch {
            Text("歌曲 \(viewModel.songs.count)")
          }
        }
      } else {
        Section("歌单") {
          ForEach(viewModel.songLists) { list in
            NavigationLink {
              SongListDetailView(
                service: songListService,
                source: list.source,
                id: list.id,
                title: list.name,
                playback: playback
              )
            } label: {
              SongListRow(list: list)
            }
          }
        }
      }

      if viewModel.isLoading {
        Section {
          HStack {
            Spacer()
            ProgressView()
            Spacer()
          }
        }
      }
    }
    .navigationTitle("搜索")
    .task {
      await viewModel.loadInitial()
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

struct SongRow: View {
  let title: String
  let subtitle: String
  let source: String
  let isLoading: Bool

  var body: some View {
    HStack {
      VStack(alignment: .leading, spacing: 4) {
        Text(title).foregroundColor(.primary)
        Text("\(subtitle) · \(sourceLabel)")
          .font(.caption)
          .foregroundColor(.secondary)
      }
      Spacer()
      if isLoading { ProgressView() }
    }
  }

  private var sourceLabel: String {
    SearchViewModel.platforms.first { $0.id == source }?.name ?? source
  }
}

struct SongListRow: View {
  let list: OnlineSongList

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(list.name)
      HStack(spacing: 8) {
        if let author = list.author { Text(author) }
        if let count = list.total { Text("\(count) 首") }
        if let playCount = list.playCount { Text(playCount) }
      }
      .font(.caption)
      .foregroundColor(.secondary)
    }
  }
}
```

**注意：** `SongListDetailView` 在 Task 9 创建。本任务可先创建占位文件使其编译：

```swift
import SwiftUI

struct SongListDetailView: View {
  @ObservedObject var playback: PlaybackController
  private let service: OnlineSongListProviding
  private let source: String
  private let id: String
  private let title: String

  init(
    service: OnlineSongListProviding,
    source: String,
    id: String,
    title: String,
    playback: PlaybackController
  ) {
    self.service = service
    self.source = source
    self.id = id
    self.title = title
    self.playback = playback
  }

  var body: some View {
    ProgressView()
      .navigationTitle(title)
  }
}
```

- [x] **Step 7: 运行测试确认通过**

```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/SearchViewModelTests
```

Expected: 7 个测试全部通过。

- [x] **Step 8: 提交**

```bash
git add LxMusic/Core/OnlineSources/OnlineSourceService.swift \
  LxMusic/Features/Search LxMusic/Features/SongList LxMusicTests/SearchViewModelTests.swift
git commit -m "feat: add search view model, history and search screen"
```

### Task 9: 歌单详情与分类浏览

**Files:**
- Create: `LxMusic/Features/SongList/SongListDetailViewModel.swift`
- Create: `LxMusic/Features/SongList/SongListDetailView.swift`（替换 Task 8 占位）
- Create: `LxMusic/Features/SongList/SongListCategoryViewModel.swift`
- Create: `LxMusic/Features/SongList/SongListCategoryView.swift`
- Modify: `LxMusic/Features/Search/SearchView.swift`（传入 service、增加分类入口）
- Test: `LxMusicTests/SongListViewModelTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/SongListViewModelTests.swift`：

```swift
import XCTest
@testable import LxMusic

private final class FakeSongListService: OnlineSongListProviding {
  var detailHandler: (String, String, Int) async throws -> OnlineSearchResult
  var tagsHandler: (String) async throws -> [OnlineTag]
  var byTagHandler: (String, String, Int) async throws -> OnlineSongListResult
  private(set) var detailCalls: [(String, Int)] = []
  private(set) var byTagCalls: [(String, String, Int)] = []

  init() {
    detailHandler = { source, id, page in
      OnlineSearchResult(
        list: [OnlineSong(raw: [
          "songmid": .string("\(id)-\(page)"),
          "name": .string("song"),
          "singer": .string("singer"),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 2,
        total: 60,
        limit: 30,
        source: source
      )
    }
    tagsHandler = { source in
      [OnlineTag(raw: ["id": .string("1"), "name": .string("华语")], fallbackSource: source)]
    }
    byTagHandler = { source, tagId, page in
      OnlineSongListResult(
        list: [OnlineSongList(raw: [
          "id": .string("\(tagId)-\(page)"),
          "name": .string("list"),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 3,
        total: 60,
        limit: 20,
        source: source
      )
    }
  }

  func songListSearch(source: String, text: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    byTagHandler(source, text, page)
  }
  func songListTags(source: String) async throws -> [OnlineTag] { try await tagsHandler(source) }
  func songListByTag(source: String, sortId: String, tagId: String, page: Int, limit: Int) async throws -> OnlineSongListResult {
    byTagCalls.append((tagId, sortId, page))
    return try await byTagHandler(source, tagId, page)
  }
  func songListDetail(source: String, id: String, page: Int, limit: Int) async throws -> OnlineSearchResult {
    detailCalls.append((id, page))
    return try await detailHandler(source, id, page)
  }
}

@MainActor
final class SongListViewModelTests: XCTestCase {
  func testDetailLoadsAndPaginates() async {
    let service = FakeSongListService()
    let viewModel = SongListDetailViewModel(service: service, source: "tx", id: "l1")

    await viewModel.load()
    XCTAssertEqual(viewModel.songs.map(\.id), ["l1-1"])
    XCTAssertEqual(viewModel.allPage, 2)

    await viewModel.loadMore()
    XCTAssertEqual(viewModel.songs.map(\.id), ["l1-1", "l1-2"])
    XCTAssertEqual(viewModel.page, 2)
    XCTAssertEqual(service.detailCalls.map(\.1), [1, 2])
  }

  func testDetailFailureSetsError() async {
    let service = FakeSongListService()
    service.detailHandler = { _, _, _ in throw OnlineSourceError.invalidResponse }
    let viewModel = SongListDetailViewModel(service: service, source: "tx", id: "l1")
    await viewModel.load()
    XCTAssertNotNil(viewModel.errorMessage)
    XCTAssertTrue(viewModel.songs.isEmpty)
  }

  func testCategoryLoadsTagsAndFirstTag() async {
    let service = FakeSongListService()
    let viewModel = SongListCategoryViewModel(service: service, source: "kw")

    await viewModel.load()
    XCTAssertEqual(viewModel.tags.map(\.name), ["华语"])
    XCTAssertEqual(viewModel.selectedTagId, "1")
    XCTAssertEqual(viewModel.lists.first?.id, "1-1")
    XCTAssertEqual(service.byTagCalls.first?.1, "hot")
  }

  func testCategoryPagination() async {
    let service = FakeSongListService()
    let viewModel = SongListCategoryViewModel(service: service, source: "kw")
    await viewModel.load()
    await viewModel.loadMore()
    XCTAssertEqual(viewModel.page, 2)
    XCTAssertEqual(viewModel.lists.count, 2)
  }
}
```

- [x] **Step 2: 运行测试确认失败**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/SongListViewModelTests
```

Expected: 编译失败，`SongListDetailViewModel` / `SongListCategoryViewModel` 不存在。

- [x] **Step 3: 实现 `SongListDetailViewModel.swift`**

```swift
import Foundation

@MainActor
final class SongListDetailViewModel: ObservableObject {
  @Published private(set) var songs: [OnlineSong] = []
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published var errorMessage: String?

  private let service: OnlineSongListProviding
  let source: String
  let id: String

  init(service: OnlineSongListProviding, source: String, id: String) {
    self.service = service
    self.source = source
    self.id = id
  }

  func load() async {
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    do {
      let result = try await service.songListDetail(
        source: source, id: id, page: 1, limit: 1000
      )
      songs = result.list
      page = 1
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func loadMore() async {
    guard page < allPage, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = page + 1
      let result = try await service.songListDetail(
        source: source, id: id, page: next, limit: 1000
      )
      songs += result.list
      page = next
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}
```

- [x] **Step 4: 实现 `SongListCategoryViewModel.swift`**

```swift
import Foundation

@MainActor
final class SongListCategoryViewModel: ObservableObject {
  @Published private(set) var tags: [OnlineTag] = []
  @Published private(set) var lists: [OnlineSongList] = []
  @Published private(set) var selectedTagId: String?
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published var errorMessage: String?

  private let service: OnlineSongListProviding
  let source: String
  private let sortId = "hot"

  init(service: OnlineSongListProviding, source: String) {
    self.service = service
    self.source = source
  }

  func load() async {
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    do {
      tags = try await service.songListTags(source: source)
      guard let first = tags.first else { return }
      selectedTagId = first.id
      await loadFirstPage(tagId: first.id)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func selectTag(_ tag: OnlineTag) async {
    guard tag.id != selectedTagId else { return }
    selectedTagId = tag.id
    lists = []
    page = 1
    allPage = 1
    await loadFirstPage(tagId: tag.id)
  }

  func loadMore() async {
    guard let tagId = selectedTagId, page < allPage, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = page + 1
      let result = try await service.songListByTag(
        source: source, sortId: sortId, tagId: tagId, page: next, limit: 20
      )
      lists += result.list
      page = next
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  private func loadFirstPage(tagId: String) async {
    do {
      let result = try await service.songListByTag(
        source: source, sortId: sortId, tagId: tagId, page: 1, limit: 20
      )
      lists = result.list
      page = 1
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}
```

- [x] **Step 5: 实现 `SongListDetailView.swift`（替换占位）**

```swift
import SwiftUI

struct SongListDetailView: View {
  @ObservedObject var playback: PlaybackController
  @StateObject private var viewModel: SongListDetailViewModel
  private let title: String

  init(
    service: OnlineSongListProviding,
    source: String,
    id: String,
    title: String,
    playback: PlaybackController
  ) {
    self.title = title
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: SongListDetailViewModel(service: service, source: source, id: id)
    )
  }

  var body: some View {
    List {
      Section {
        Button {
          playback.play(
            queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
            startingAt: 0
          )
        } label: {
          Label("播放全部", systemImage: "play.fill")
        }
        .disabled(viewModel.songs.isEmpty)
      }

      Section("歌曲 \(viewModel.songs.count)") {
        ForEach(Array(viewModel.songs.enumerated()), id: \.element.id) { index, song in
          Button {
            playback.play(
              queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
              startingAt: index
            )
          } label: {
            SongRow(
              title: song.name,
              subtitle: song.singer,
              source: song.source,
              isLoading: playback.loadingSongID == song.id
            )
          }
        }
        if viewModel.page < viewModel.allPage {
          Button {
            Task { await viewModel.loadMore() }
          } label: {
            if viewModel.isLoadingMore {
              ProgressView()
            } else {
              Text("加载更多")
            }
          }
        }
      }

      if viewModel.isLoading {
        Section {
          HStack {
            Spacer()
            ProgressView()
            Spacer()
          }
        }
      }
    }
    .navigationTitle(title)
    .task {
      if viewModel.songs.isEmpty { await viewModel.load() }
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

- [x] **Step 6: 实现 `SongListCategoryView.swift`**

```swift
import SwiftUI

struct SongListCategoryView: View {
  @ObservedObject var playback: PlaybackController
  @StateObject private var viewModel: SongListCategoryViewModel

  init(service: OnlineSongListProviding, source: String, playback: PlaybackController) {
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: SongListCategoryViewModel(service: service, source: source)
    )
  }

  var body: some View {
    List {
      if !viewModel.tags.isEmpty {
        Section {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
              ForEach(viewModel.tags) { tag in
                Button {
                  Task { await viewModel.selectTag(tag) }
                } label: {
                  Text(tag.name)
                    .font(.subheadline)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                      tag.id == viewModel.selectedTagId
                        ? Color.accentColor.opacity(0.2)
                        : Color.secondary.opacity(0.12)
                    )
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
              }
            }
            .padding(.vertical, 4)
          }
        }
      }

      Section("歌单") {
        ForEach(viewModel.lists) { list in
          NavigationLink {
            SongListDetailView(
              service: viewModel.service,
              source: list.source,
              id: list.id,
              title: list.name,
              playback: playback
            )
          } label: {
            SongListRow(list: list)
          }
        }
        if viewModel.page < viewModel.allPage {
          Button {
            Task { await viewModel.loadMore() }
          } label: {
            if viewModel.isLoadingMore {
              ProgressView()
            } else {
              Text("加载更多")
            }
          }
        }
      }

      if viewModel.isLoading {
        Section {
          HStack {
            Spacer()
            ProgressView()
            Spacer()
          }
        }
      }
    }
    .navigationTitle("歌单分类")
    .task {
      if viewModel.tags.isEmpty { await viewModel.load() }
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

`SongListCategoryViewModel` 需要暴露 service 给详情页，增加：

```swift
  private let service: OnlineSongListProviding
```
改为 `let service: OnlineSongListProviding`（去掉 private）。

- [x] **Step 7: 更新 `SearchView.swift`**

1. 增加属性：
```swift
  let songListService: OnlineSongListProviding
```
2. 歌单 Section 标题改为带分类入口：
```swift
        Section {
          NavigationLink("分类浏览") {
            SongListCategoryView(
              service: songListService,
              source: viewModel.source == "all" ? "kw" : viewModel.source,
              playback: playback
            )
          }
          ForEach(viewModel.songLists) { list in
            NavigationLink {
              SongListDetailView(
                service: songListService,
                source: list.source,
                id: list.id,
                title: list.name,
                playback: playback
              )
            } label: {
              SongListRow(list: list)
            }
          }
        } header: {
          Text("歌单")
        }
```

- [x] **Step 8: 运行测试确认通过**

```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/SongListViewModelTests
```

Expected: 4 个测试全部通过。

- [x] **Step 9: 提交**

```bash
git add LxMusic/Features/SongList LxMusic/Features/Search/SearchView.swift \
  LxMusicTests/SongListViewModelTests.swift
git commit -m "feat: add song list detail and category browsing"
```

### Task 10: 排行榜与榜单详情

**Files:**
- Create: `LxMusic/Features/Leaderboard/LeaderboardViewModel.swift`
- Create: `LxMusic/Features/Leaderboard/LeaderboardView.swift`
- Create: `LxMusic/Features/Leaderboard/BoardDetailViewModel.swift`
- Create: `LxMusic/Features/Leaderboard/BoardDetailView.swift`
- Test: `LxMusicTests/LeaderboardViewModelTests.swift`

- [x] **Step 1: 写失败测试**

`LxMusicTests/LeaderboardViewModelTests.swift`：

```swift
import XCTest
@testable import LxMusic

private final class FakeBoardService: OnlineBoardProviding {
  var boardsHandler: (String) async throws -> OnlineBoardListResult
  var songsHandler: (String, String, Int) async throws -> OnlineSearchResult
  private(set) var boardsCalls: [String] = []
  private(set) var songsCalls: [(String, String, Int)] = []

  init() {
    boardsHandler = { source in
      OnlineBoardListResult(
        list: [OnlineBoard(raw: [
          "id": .string("\(source)-16"),
          "name": .string("热歌榜"),
          "bangid": .string("16"),
          "source": .string(source),
        ], fallbackSource: source)],
        source: source
      )
    }
    songsHandler = { source, bangid, page in
      OnlineSearchResult(
        list: [OnlineSong(raw: [
          "songmid": .string("\(bangid)-\(page)"),
          "name": .string("song"),
          "singer": .string("singer"),
          "source": .string(source),
        ], fallbackSource: source)],
        allPage: 2,
        total: 60,
        limit: 30,
        source: source
      )
    }
  }

  func boards(source: String) async throws -> OnlineBoardListResult {
    boardsCalls.append(source)
    return try await boardsHandler(source)
  }

  func boardSongs(source: String, bangid: String, page: Int, limit: Int) async throws -> OnlineSearchResult {
    songsCalls.append((source, bangid, page))
    return try await songsHandler(source, bangid, page)
  }
}

@MainActor
final class LeaderboardViewModelTests: XCTestCase {
  func testLoadBoards() async {
    let service = FakeBoardService()
    let viewModel = LeaderboardViewModel(service: service)
    await viewModel.load()
    XCTAssertEqual(viewModel.boards.first?.name, "热歌榜")
    XCTAssertEqual(viewModel.source, "kw")
    XCTAssertEqual(service.boardsCalls, ["kw"])
  }

  func testSwitchSourceCachesBoards() async {
    let service = FakeBoardService()
    let viewModel = LeaderboardViewModel(service: service)
    await viewModel.load()
    await viewModel.selectSource("tx")
    XCTAssertEqual(viewModel.source, "tx")
    XCTAssertEqual(viewModel.boards.first?.id, "tx-16")
    XCTAssertEqual(service.boardsCalls, ["kw", "tx"])

    await viewModel.selectSource("kw")
    XCTAssertEqual(viewModel.boards.first?.id, "kw-16")
    XCTAssertEqual(service.boardsCalls, ["kw", "tx"])
  }

  func testBoardDetailPaginates() async {
    let service = FakeBoardService()
    let viewModel = BoardDetailViewModel(service: service, source: "kw", bangid: "16")
    await viewModel.load()
    XCTAssertEqual(viewModel.songs.map(\.id), ["16-1"])
    XCTAssertEqual(viewModel.allPage, 2)

    await viewModel.loadMore()
    XCTAssertEqual(viewModel.songs.map(\.id), ["16-1", "16-2"])
    XCTAssertEqual(service.songsCalls.map(\.2), [1, 2])
  }

  func testBoardDetailFailure() async {
    let service = FakeBoardService()
    service.songsHandler = { _, _, _ in throw OnlineSourceError.invalidResponse }
    let viewModel = BoardDetailViewModel(service: service, source: "kw", bangid: "16")
    await viewModel.load()
    XCTAssertNotNil(viewModel.errorMessage)
  }

  func testBoardFailureSetsError() async {
    let service = FakeBoardService()
    service.boardsHandler = { _ in throw OnlineSourceError.invalidResponse }
    let viewModel = LeaderboardViewModel(service: service)
    await viewModel.load()
    XCTAssertNotNil(viewModel.errorMessage)
    XCTAssertTrue(viewModel.boards.isEmpty)
  }
}
```

- [x] **Step 2: 运行测试确认失败**

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/LeaderboardViewModelTests
```

Expected: 编译失败，`LeaderboardViewModel` / `BoardDetailViewModel` 不存在。

- [x] **Step 3: 实现 `LeaderboardViewModel.swift`**

```swift
import Foundation

@MainActor
final class LeaderboardViewModel: ObservableObject {
  @Published private(set) var source = "kw"
  @Published private(set) var boards: [OnlineBoard] = []
  @Published private(set) var isLoading = false
  @Published var errorMessage: String?

  static let sources = ["kw", "kg", "tx", "wy", "mg"]

  private let service: OnlineBoardProviding
  private var cache: [String: OnlineBoardListResult] = [:]

  init(service: OnlineBoardProviding) {
    self.service = service
  }

  func load() async {
    await load(source: source)
  }

  func selectSource(_ source: String) async {
    guard source != self.source else { return }
    self.source = source
    boards = []
    await load(source: source)
  }

  private func load(source: String) async {
    if let cached = cache[source] {
      boards = cached.list
      errorMessage = nil
      return
    }
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    do {
      let result = try await service.boards(source: source)
      cache[source] = result
      guard source == self.source else { return }
      boards = result.list
    } catch {
      guard source == self.source else { return }
      errorMessage = error.localizedDescription
    }
  }
}
```

- [x] **Step 4: 实现 `BoardDetailViewModel.swift`**

```swift
import Foundation

@MainActor
final class BoardDetailViewModel: ObservableObject {
  @Published private(set) var songs: [OnlineSong] = []
  @Published private(set) var page = 1
  @Published private(set) var allPage = 1
  @Published private(set) var isLoading = false
  @Published private(set) var isLoadingMore = false
  @Published var errorMessage: String?

  private let service: OnlineBoardProviding
  let source: String
  let bangid: String

  init(service: OnlineBoardProviding, source: String, bangid: String) {
    self.service = service
    self.source = source
    self.bangid = bangid
  }

  func load() async {
    isLoading = true
    defer { isLoading = false }
    errorMessage = nil
    do {
      let result = try await service.boardSongs(
        source: source, bangid: bangid, page: 1, limit: 30
      )
      songs = result.list
      page = 1
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func loadMore() async {
    guard page < allPage, !isLoadingMore else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let next = page + 1
      let result = try await service.boardSongs(
        source: source, bangid: bangid, page: next, limit: 30
      )
      songs += result.list
      page = next
      allPage = result.allPage
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}
```

- [x] **Step 5: 实现 `LeaderboardView.swift` 与 `BoardDetailView.swift`**

`LeaderboardView.swift`：

```swift
import SwiftUI

struct LeaderboardView: View {
  @ObservedObject var viewModel: LeaderboardViewModel
  @ObservedObject var playback: PlaybackController

  var body: some View {
    List {
      Section {
        Picker("平台", selection: Binding(
          get: { viewModel.source },
          set: { value in Task { await viewModel.selectSource(value) } }
        )) {
          ForEach(LeaderboardViewModel.sources, id: \.self) { source in
            Text(sourceName(source)).tag(source)
          }
        }
        .pickerStyle(.menu)
      }

      Section("榜单") {
        ForEach(viewModel.boards) { board in
          NavigationLink {
            BoardDetailView(
              service: viewModel.service,
              source: board.source,
              bangid: board.bangid,
              title: board.name,
              playback: playback
            )
          } label: {
            HStack {
              Image(systemName: "chart.bar.fill")
                .foregroundColor(.accentColor)
              Text(board.name)
            }
          }
        }
      }

      if viewModel.isLoading {
        Section {
          HStack {
            Spacer()
            ProgressView()
            Spacer()
          }
        }
      }
    }
    .navigationTitle("排行榜")
    .task {
      if viewModel.boards.isEmpty { await viewModel.load() }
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

  private func sourceName(_ id: String) -> String {
    SearchViewModel.platforms.first { $0.id == id }?.name ?? id
  }
}
```

`LeaderboardViewModel` 需要把 `private let service` 改为 `let service` 以便传给详情页。

`BoardDetailView.swift`：

```swift
import SwiftUI

struct BoardDetailView: View {
  @ObservedObject var playback: PlaybackController
  @StateObject private var viewModel: BoardDetailViewModel
  private let title: String

  init(
    service: OnlineBoardProviding,
    source: String,
    bangid: String,
    title: String,
    playback: PlaybackController
  ) {
    self.title = title
    self.playback = playback
    _viewModel = StateObject(
      wrappedValue: BoardDetailViewModel(service: service, source: source, bangid: bangid)
    )
  }

  var body: some View {
    List {
      Section {
        Button {
          playback.play(
            queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
            startingAt: 0
          )
        } label: {
          Label("播放全部", systemImage: "play.fill")
        }
        .disabled(viewModel.songs.isEmpty)
      }

      Section("歌曲 \(viewModel.songs.count)") {
        ForEach(Array(viewModel.songs.enumerated()), id: \.element.id) { index, song in
          Button {
            playback.play(
              queue: viewModel.songs.map(MusicInfo.init(onlineSong:)),
              startingAt: index
            )
          } label: {
            SongRow(
              title: song.name,
              subtitle: song.singer,
              source: song.source,
              isLoading: playback.loadingSongID == song.id
            )
          }
        }
        if viewModel.page < viewModel.allPage {
          Button {
            Task { await viewModel.loadMore() }
          } label: {
            if viewModel.isLoadingMore {
              ProgressView()
            } else {
              Text("加载更多")
            }
          }
        }
      }

      if viewModel.isLoading {
        Section {
          HStack {
            Spacer()
            ProgressView()
            Spacer()
          }
        }
      }
    }
    .navigationTitle(title)
    .task {
      if viewModel.songs.isEmpty { await viewModel.load() }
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

- [x] **Step 6: 运行测试确认通过**

```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  -only-testing:LxMusicTests/LeaderboardViewModelTests
```

Expected: 5 个测试全部通过。

- [x] **Step 7: 提交**

```bash
git add LxMusic/Features/Leaderboard LxMusicTests/LeaderboardViewModelTests.swift
git commit -m "feat: add leaderboard list and board detail screens"
```

### Task 11: 应用容器装配与底部导航

**Files:**
- Modify: `LxMusic/App/AppContainer.swift`
- Modify: `LxMusic/App/RootView.swift`
- Modify: `LxMusic/Core/OnlineSources/MusicSDKRuntime.swift`（增加不可用实现）
- Modify: `LxMusic/Features/Leaderboard/LeaderboardViewModel.swift`（暴露 service）

- [x] **Step 1: 增加 `UnavailableMusicSDK`**

在 `MusicSDKRuntime.swift` 的 `MusicSDKCalling` 协议之后追加：

```swift
struct UnavailableMusicSDK: MusicSDKCalling {
  func call(source: String, module: String, method: String, arguments: [Any]) async throws -> String {
    throw MusicSDKRuntimeError.bundleMissing
  }
}
```

- [x] **Step 2: 装配 `AppContainer`**

`AppContainer.swift` 完整替换为：

```swift
import Foundation

@MainActor
final class AppContainer: ObservableObject {
  let scriptStore = ScriptStore()
  let player = PlayerEngine()
  let httpClient = HTTPClient()
  let sourceManager: ScriptSourceManager
  let onlineService: OnlineSourceService

  init() {
    let sourceManager = ScriptSourceManager(
      scriptStore: scriptStore,
      httpClient: httpClient,
      preloadScript: Self.loadPreloadScript(),
      bundledScript: Self.loadBundledDefaultScript()
    )
    self.sourceManager = sourceManager

    let runtime: MusicSDKCalling
    if let created = try? MusicSDKRuntime(http: httpClient) {
      runtime = created
    } else {
      runtime = UnavailableMusicSDK()
    }
    onlineService = OnlineSourceService(
      runtime: runtime,
      cache: OnlineSourceCache()
    )
  }

  lazy var playback = PlaybackController(player: player, sources: sourceManager)

  func loadSongs() -> [MusicInfo] {
    guard let url = Bundle.main.url(forResource: "sample_songs", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let songs = try? JSONDecoder().decode([MusicInfo].self, from: data) else {
      return []
    }
    return songs
  }

  static func loadPreloadScript() -> String {
    guard let url = Bundle.main.url(forResource: "user-api-preload", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      return ""
    }
    return script
  }

  static func loadBundledDefaultScript() -> String? {
    guard let url = Bundle.main.url(forResource: "default-source", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8) else {
      return nil
    }
    return script
  }
}
```

**注意：** 本文件为完整替换，Task 7 中的 `AppContainer` 版本（含 `playback` 声明）被此版本取代；`RootView` 自建 `PlaybackController`，因此 `lazy var playback` 仅作为后续播放详情页的共享入口保留。

- [x] **Step 3: 重写 `RootView` 为底部 TabView**

```swift
import SwiftUI

struct RootView: View {
  @ObservedObject var container: AppContainer
  @StateObject private var playback: PlaybackController
  @StateObject private var search: SearchViewModel
  @StateObject private var leaderboard: LeaderboardViewModel

  init(container: AppContainer) {
    self.container = container
    _playback = StateObject(
      wrappedValue: PlaybackController(
        player: container.player,
        sources: container.sourceManager
      )
    )
    _search = StateObject(
      wrappedValue: SearchViewModel(service: container.onlineService)
    )
    _leaderboard = StateObject(
      wrappedValue: LeaderboardViewModel(service: container.onlineService)
    )
  }

  var body: some View {
    TabView {
      NavigationView {
        LibraryView(container: container, playback: playback)
          .navigationTitle("音乐库")
      }
      .tabItem {
        Label("音乐库", systemImage: "music.note.list")
      }

      NavigationView {
        SearchView(
          viewModel: search,
          playback: playback,
          songListService: container.onlineService
        )
      }
      .tabItem {
        Label("搜索", systemImage: "magnifyingglass")
      }

      NavigationView {
        LeaderboardView(viewModel: leaderboard, playback: playback)
      }
      .tabItem {
        Label("排行榜", systemImage: "chart.bar")
      }

      NavigationView {
        SettingsView(container: container, sourceManager: container.sourceManager)
      }
      .tabItem {
        Label("设置", systemImage: "gearshape")
      }
    }
    .safeAreaInset(edge: .bottom) {
      MiniPlayerView(player: container.player)
    }
    .task {
      await container.sourceManager.loadScript()
    }
  }
}
```

- [x] **Step 4: 暴露 `LeaderboardViewModel.service`**

把 `LeaderboardViewModel` 中的：

```swift
  private let service: OnlineBoardProviding
```

改为：

```swift
  let service: OnlineBoardProviding
```

- [x] **Step 5: 构建并运行全量测试**

```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14'
```

Expected: 全部测试通过，构建成功。

- [x] **Step 6: 提交**

```bash
git add LxMusic/App/AppContainer.swift LxMusic/App/RootView.swift \
  LxMusic/Core/OnlineSources/MusicSDKRuntime.swift \
  LxMusic/Features/Leaderboard/LeaderboardViewModel.swift
git commit -m "feat: wire online sources into tab navigation"
```

---

### Task 12: 允许 HTTP、空态与失败提示

**Files:**
- Modify: `project.yml`
- Modify: `LxMusic/Features/Search/SearchView.swift`
- Modify: `LxMusic/Features/Leaderboard/LeaderboardView.swift`
- Modify: `LxMusic/Features/SongList/SongListDetailView.swift`
- Modify: `LxMusic/Features/Leaderboard/BoardDetailView.swift`

- [x] **Step 1: 配置 ATS**

在 `project.yml` 的 `LxMusic.info.properties` 下增加：

```yaml
        NSAppTransportSecurity:
          NSAllowsArbitraryLoads: true
```

完整片段：

```yaml
    info:
      path: LxMusic/Info.plist
      properties:
        CFBundleDisplayName: LxMusic
        CFBundleShortVersionString: "0.1.0"
        CFBundleVersion: "1"
        UIFileSharingEnabled: true
        LSSupportsOpeningDocumentsInPlace: true
        NSAppTransportSecurity:
          NSAllowsArbitraryLoads: true
        UILaunchScreen: {}
        UIBackgroundModes:
          - audio
        UISupportedInterfaceOrientations:
          - UIInterfaceOrientationPortrait
```

- [x] **Step 2: 增加搜索空态**

在 `SearchView.swift` 的歌曲 Section 中，`ForEach` 之后、加载更多按钮之前插入：

```swift
          if viewModel.didSearch,
             !viewModel.isLoading,
             viewModel.songs.isEmpty {
            Text("没有找到相关歌曲")
              .foregroundColor(.secondary)
          }
```

在歌单 Section 的 `ForEach` 之后插入：

```swift
          if viewModel.didSearch,
             !viewModel.isLoading,
             viewModel.songLists.isEmpty {
            Text("没有找到相关歌单")
              .foregroundColor(.secondary)
          }
```

- [x] **Step 3: 增加榜单空态**

在 `LeaderboardView.swift` 的榜单 `ForEach` 之后插入：

```swift
        if !viewModel.isLoading, viewModel.boards.isEmpty {
          Text("暂无榜单数据")
            .foregroundColor(.secondary)
        }
```

- [x] **Step 4: 详情页空态**

在 `SongListDetailView.swift` 与 `BoardDetailView.swift` 的歌曲 `ForEach` 之后插入：

```swift
        if !viewModel.isLoading, viewModel.songs.isEmpty {
          Text("暂无歌曲")
            .foregroundColor(.secondary)
        }
```

- [x] **Step 5: 重新生成工程并全量测试**

```bash
xcodegen generate
plutil -p LxMusic/Info.plist | grep -A 2 NSAppTransportSecurity
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14'
```

Expected: 输出 `NSAllowsArbitraryLoads => 1`，测试全部通过。

- [x] **Step 6: 提交**

```bash
git add project.yml LxMusic/Info.plist LxMusic/Features/Search/SearchView.swift \
  LxMusic/Features/Leaderboard LxMusic/Features/SongList
git commit -m "chore: allow http traffic and add empty states"
```

### Task 13: 全量测试与模拟器验收

**Files:** 无（仅验证）

- [x] **Step 1: 全量测试**

```bash
xcodegen generate
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' \
  2>&1 | tee /tmp/lx-online-tests.log
```

Expected: `** TEST SUCCEEDED **`，无失败用例。

失败时用以下命令定位：

```bash
grep -E "error:|failed|FAIL" /tmp/lx-online-tests.log | head -40
```

- [x] **Step 2: 构建并安装到模拟器**

```bash
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,id=5390E58E-C368-4475-9CF7-88EA62987E14' build
xcrun simctl boot 5390E58E-C368-4475-9CF7-88EA62987E14 2>/dev/null || true
APP_PATH="$(xcodebuild -project LxMusic.xcodeproj -scheme LxMusic \
  -configuration Debug -showBuildSettings 2>/dev/null \
  | awk -F' = ' '/ BUILT_PRODUCTS_DIR /{print $2}' | head -1)/LxMusic.app"
xcrun simctl install 5390E58E-C368-4475-9CF7-88EA62987E14 "$APP_PATH"
xcrun simctl launch 5390E58E-C368-4475-9CF7-88EA62987E14 com.hopedeng.lxmusic
```

Expected: 应用启动，底部出现 4 个 Tab。

- [x] **Step 3: 手动验证清单**

逐项确认：

- [ ] 音乐库 Tab 显示示例歌曲，点击可播放，MiniPlayer 出现。
- [ ] 搜索 Tab 默认展示热搜（酷我）。
- [ ] 搜索「周杰伦」+ 全部平台：合并 5 源结果，来源标签各不相同。
- [ ] 切到单平台「酷我」搜索，结果分页可加载更多。
- [ ] 输入关键字时仅酷我单平台出现联想；切「全部」后联想消失。
- [ ] 搜索后历史出现，重复搜索去重，清空历史生效。
- [ ] 切换到「歌单」模式搜索「华语」，进入歌单详情，播放全部可用。
- [ ] 搜索页歌单模式进入「分类浏览」，切换分类可加载歌单。
- [ ] 排行榜 Tab 显示酷我榜单，切换平台后榜单刷新。
- [ ] 进入榜单详情，歌曲可播放、可加载更多。
- [ ] 断网后搜索，出现「在线源返回错误…」或请求失败提示，应用不崩溃。

- [x] **Step 4: 检查运行日志**

```bash
xcrun simctl spawn 5390E58E-C368-4475-9CF7-88EA62987E14 \
  log show --last 5m --predicate 'process == "LxMusic"' --style compact 2>/dev/null \
  | grep -Ei "error|exception|jsc|music-sdk" | head -40
```

Expected: 无未捕获的 `JSContext` 异常、无 `music-sdk.js` 缺失。

- [x] **Step 5: 更新计划记录**

在本文件末尾「执行记录」追加实际结果、偏差与遗留问题（真实歌曲封面/时长、部分平台风控等）。

- [x] **Step 6: 提交**

```bash
git add docs/superpowers/plans/2026-11-15-ios-online-sources.md
git commit -m "docs: record online sources verification results"
```

---

### Task 14: 打包未签名 ipa 与文档

**Files:**
- Modify: `README.md`
- Modify: `.gitignore`（如 `*.ipa` 未忽略）

- [x] **Step 1: 构建 Release archive**

```bash
rm -rf /tmp/lx-online-ipa && mkdir -p /tmp/lx-online-ipa
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic \
  -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -archivePath /tmp/lx-online-ipa/LxMusic.xcarchive archive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
```

Expected: `** ARCHIVE SUCCEEDED **`。

- [x] **Step 2: 打包 ipa**

```bash
mkdir -p /tmp/lx-online-ipa/ipa/Payload
cp -R /tmp/lx-online-ipa/LxMusic.xcarchive/Products/Applications/LxMusic.app \
  /tmp/lx-online-ipa/ipa/Payload/
cd /tmp/lx-online-ipa/ipa && zip -qry /tmp/lx-online-ipa/LxMusic-unsigned.ipa Payload
cp /tmp/lx-online-ipa/LxMusic-unsigned.ipa "$OLDPWD/LxMusic-unsigned.ipa"
ls -lh "$OLDPWD/LxMusic-unsigned.ipa"
shasum -a 256 "$OLDPWD/LxMusic-unsigned.ipa"
```

Expected: 生成 ipa，大小显著大于上一版（含 `music-sdk.js` 资源）。

- [x] **Step 3: 更新 README**

在 `README.md` 的「构建」章节后追加：

````markdown
## 在线音源（musicSdk）

搜索、歌单与排行榜通过 JavaScriptCore 复用 Android 版 musicSdk。

同步 Android 源码（默认读取同级 `../lx-music-mobile`）：

```bash
bash Tools/music-sdk/sync.sh
```

安装依赖并打包（产物为 `LxMusic/Resources/music-sdk.js`，需提交）：

```bash
npm install --prefix Tools/music-sdk
npm run build --prefix Tools/music-sdk
node Tools/music-sdk/smoke.mjs
```

注意：

- `Vendor/music-sdk/src/utils/{index,utils,request,nativeModules/crypto}.js` 与 `Vendor/music-sdk/shims/*` 为手写 shim，`sync.sh` 不会覆盖。
- 应用通过 `NSAllowsArbitraryLoads` 允许各平台 HTTP 接口，仅用于个人自用。
- 若启动后搜索提示「缺少 music-sdk.js 资源」，先执行上面的构建命令。
````

- [x] **Step 4: 确认 `.gitignore`**

确认包含：

```
*.ipa
Tools/music-sdk/node_modules/
```

- [ ] **Step 5: 真机验收**

用 TrollStore 安装新 ipa，重复 Task 13 Step 3 的清单，并额外确认：

- [ ] 冷启动不崩溃。
- [ ] 搜索任一平台可播放，切后台继续播放。
- [ ] 锁屏控制上一首/下一首在搜索队列中循环。
- [ ] 导入自定义音源脚本后，搜索与播放仍正常。

- [x] **Step 6: 提交**

```bash
git add README.md .gitignore
git commit -m "docs: document musicSdk sync and bundle workflow"
```

---

## 执行记录

完成日期：2026-11-15

### 测试

- 单元测试 87 个全部通过（`xcodebuild test`，iPhone 16 / iOS 18.6 模拟器）。
- 覆盖：Crypto、MusicSDKRuntime、OnlineModels、OnlineSourceService、ScriptSourceManager、Playback、Search、SongList、Leaderboard。

### 真实网络链路验证（musicSdk @ 0669d1b）

| 能力 | kw | kg | tx | wy | mg |
| --- | --- | --- | --- | --- | --- |
| 歌曲搜索 | 可用 | 可用 | 可用 | 不可用 | 可用 |
| 联想 | 可用 | — | — | — | — |
| 热搜 | 可用 | — | — | — | — |
| 榜单列表 | 可用 | 可用 | 可用 | 可用 | 可用 |
| 榜单详情 | 不可用 | 可用 | 可用 | 不可用 | 可用 |
| 歌单搜索 | 可用 | 可用 | 不可用 | 不可用 | 可用 |
| 歌单分类 | 可用 | 可用 | 未验证 | 不可用 | 可用 |
| 歌单详情 | 可用 | 可用 | 未验证 | 不可用 | 可用 |

失败原因均来自上游 `src/utils/musicSdk`（Android 同代码同表现），不是 iOS 移植缺陷：

- wy 搜索/歌单使用 eapi（`AES/ECB/NoPadding`）。明文长度不是 16 的倍数时，Java 与 CommonCrypto 都会拒绝，报 `aes encrypt failed`。实测 264 字节，非对齐。
- kw 榜单详情使用 `wbdCrypto.buildParam`，同样 ECB-NoPadding 非对齐。
- wy 榜单详情 `weapi({ id, n: 100000 })` 被网易拒绝，返回 `try max num`。
- tx 歌单搜索接口 `c.y.qq.com/soso/fcgi-bin/client_music_search_songlist` 连续重试失败，返回 `max retry`。

已修复的上游问题：

- wy `weapi` 的 `secretKey` 由 `String(Math.random()).substring(2, 18)` 生成，可能不足 16 字符导致 AES key 非法。`Tools/music-sdk/sync.sh` 在同步后追加 `.padEnd(16, '0')` 补丁。

### 自定义音源播放修复

现象：搜索页与歌单歌曲播放时报「酷我歌曲ID不存在」。

原因：`SourceRuntime` 把 `MusicInfo.jsonObject`（`{id,name,singer,source,meta:{...}}`）直接传给用户音源；Android 端传给自定义源的是 `toOldMusicInfo()` 的扁平旧格式（`songmid`/`hash`/`types`/`_types`/`typeUrl` 在顶层）。脚本读取 `musicInfo.hash ?? musicInfo.songmid` 得到 `undefined`，请求变成 `/url/kw/undefined/128k`。

修复：`MusicInfo` 新增 `legacyObject`，平铺 `meta` 并补齐 `songmid`/`songId`/`img`/`albumName`/`interval`/`typeUrl`，`SourceRuntime.musicURL` 改用该结构。新增 3 个测试：扁平契约、id 回退、用真实 `default-source.js` 断言请求路径为 `/url/kw/12345/128k`。

### 偏差

- `SourceRuntime.http` 由 `HTTPClient` 改为 `HTTPRequesting`，便于注入测试替身。
- `OnlineBoard.id` 改为 `"<source>-<bangid>"`，避免跨平台榜单 id 冲突。
- `ScriptSourceManagerTests` 的 fixture handler 使用 `async`，因为 `user-api-preload.js` 会对返回值调用 `.then()`。
- 搜索页与详情页列表使用数组下标作为 `ForEach` id，避免跨源歌曲 id 重复。

### 遗留

- 播放 URL 仍依赖用户导入自定义音源：musicSdk 的 `api-source` 为空，`getMusicUrl` 必然抛 `Api is not found`；`ScriptSourceManager` 已回退到用户音源。
- `NSAllowsArbitraryLoads` 仅为个人自用，上架需改为域名白名单。
- 真机 TrollStore 验收（后台播放、锁屏、导入）待执行。


## UI Sprint 1（2026-11-16）

- 修复 MiniPlayer 顶掉 TabBar：`safeAreaInset` 下放到各 Tab 内容，播放页使用 `fullScreenCover`。
- 新增设计系统、MiniPlayer 重构、全屏播放页（黑胶/歌词切换、进度拖动、循环模式、播放队列）。
- 歌词链路：`SourceRuntime.lyric` + `ScriptSourceManager` + `BuiltInLyricProvider` + `LyricService` + `LyricParser`；内置 musicSdk 通过 `entry.js` 的 `module: "root"` 调用。
- 新增 25 个测试，全量 112 个通过；模拟器安装启动正常；新 ipa 466K。
- 详细 backlog 见 `docs/superpowers/plans/2026-11-16-agile-backlog.md`。

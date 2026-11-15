# 原生 iOS 纵向切片设计

- 日期：2026-11-15
- 状态：已确认，待实现
- 适用项目：`lx-music-ios`（原生 Swift 版，替代 React Native 的 `lx-music-mobile`）

## 1. 背景与目标

现有 `lx-music-mobile` 是 React Native 应用，主要面向 Android。其在线播放能力依赖用户导入的「自定义音源」JS 脚本，这些脚本在 Android 上由 QuickJS 执行，宿主通过预加载脚本 `user-api-preload.js` 提供 `lx.request`、`lx.utils.crypto`、定时器等能力。

iOS 上缺少对应原生实现，直接适配 RN 成本高且问题多，因此改为新建原生 iOS 应用。本 spec 只覆盖第一个子项目：**纵向切片**，用于验证最关键、风险最高的链路：Swift 壳 → JavaScriptCore 执行真实音源脚本 → 取得播放 URL → AVPlayer 播放 → 后台/锁屏控制。

纵向切片成功后，再按子项目推进数据层、完整页面、播放器页、同步与平台能力。

## 2. 范围

### 2.1 本切片包含

- 新建 Xcode 工程 `LxMusic`（SwiftUI + UIKit 混合，最低 iOS 15）。
- 歌单页：内置示例歌曲列表（3–5 首，覆盖多平台 `musicInfo`）。
- 音源脚本管理：内置默认脚本 + 通过 `UIDocumentPicker` 导入 `.js` 脚本并持久化到沙盒。
- JavaScriptCore 音源引擎：完整移植 `user-api-preload.js` 协议与宿主函数。
- 播放引擎：`AVAudioSession` + `AVPlayer` + 后台播放 + 锁屏 Now Playing + 远程控制。
- 底部迷你播放器。
- 单元测试与集成测试（见第 8 节）。

### 2.2 本切片不包含

- 在线搜索、排行榜、评论。
- 歌单/收藏/历史持久化与导入导出。
- 歌词、下载、同步、主题、本地音乐。
- 音质切换、播放缓存、多音源自动切源。
- 完整播放器页。

## 3. 技术栈与工程结构

- 语言：Swift 5.9+
- UI：SwiftUI 为主；后续复杂列表/歌词用 UIKit 承载
- 部署目标：iOS 15.0
- Bundle ID：`com.hopedeng.lxmusic`（可改）
- 项目路径：`/Users/hope_deng/works/mine/lx-music/lx-music-ios`
- 无第三方依赖；加密使用系统 `CommonCrypto`、`Security`、`CryptoKit`（如需）

目录结构：

```
LxMusic/
  App/                     入口、依赖容器、AppDelegate
  Core/
    SourceEngine/          JSC 运行时、preload 注入、宿主桥、脚本管理
    Player/                AVAudioSession、AVPlayer、Now Playing、远程控制
    Network/               URLSession 封装、请求取消
    Crypto/                Base64、MD5、AES、RSA
    Storage/               脚本文件与设置存储
  Models/                  歌曲、音源、错误模型
  Features/
    Library/               歌单页
    Player/                迷你播放器
    Settings/              音源脚本导入
  Resources/
    user-api-preload.js    与 Android 版逐字一致
```

## 4. 音源引擎（核心）

### 4.1 线程模型

- 每个音源脚本对应一个 `JSContext`，所有对该 context 的访问集中在一条串行 `DispatchQueue`。
- 宿主 Bridge 以 Swift `actor` 或串行队列封装，保证 JS 回调与脚本调用不并发。
- `URLSession` 回调完成后，切回 JS 队列再调用 `__lx_native__`。

### 4.2 加载流程

与 Android `QuickJS.createJSEnv` 一致：

1. 生成随机 `key`（UUID）。
2. 注入宿主函数（见 4.3）。
3. `evaluateScript(preloadScript)`。
4. 调用 `globalThis.lx_setup(key, id, name, description, version, author, homepage, rawScript)`。
5. `evaluateScript(userScript)`。
6. 等待脚本触发 `lx.send(EVENT_NAMES.inited, ...)`，宿主收到 `init` 事件后记录该脚本支持的 `sources` 与 `qualitys`。

脚本加载失败时捕获 JS 异常，向 UI 返回可读错误；若 `init` 未发生则视为加载失败。

### 4.3 宿主函数契约

preload 期望以下全局函数存在（在 eval preload 之前注入）：

| 函数 | 参数 | 返回 | 语义 |
|---|---|---|---|
| `__lx_native_call__` | `key, action, data(JSON string)` | 无 | 脚本 → 宿主事件入口；`key` 必须匹配，否则忽略 |
| `__lx_native_call__set_timeout` | `id, timeoutMs` | 无 | 延迟后在 JS 队列调用 `__lx_native__('__set_timeout__', id)` |
| `__lx_native_call__utils_str2b64` | `str` | base64 字符串 | UTF-8 编码后 Base64 |
| `__lx_native_call__utils_b642buf` | `base64` | JSON 数组字符串 | Base64 解码为字节，按 **有符号 Int8** 输出 JSON 数组（与 Java byte 一致） |
| `__lx_native_call__utils_str2md5` | `urlEncodedStr` | 小写 hex | 先 URLDecode，再对 UTF-8 字节计算 MD5 |
| `__lx_native_call__utils_aes_encrypt` | `dataB64, keyB64, ivB64, mode` | base64 | `ivB64` 为空用 ECB-NoPadding，否则 CBC-PKCS7；IV 取前 16 字节不足补 0；输出无换行 Base64 |
| `__lx_native_call__utils_rsa_encrypt` | `dataB64, publicKeyBase64DER, padding` | base64 | 公钥为去掉 PEM 头的 X.509 DER；`padding` 为 `RSA/ECB/NoPadding` 或 `RSA/ECB/OAEPWithSHA1AndMGF1Padding` |

宿主 → 脚本：通过 `__lx_native__(key, action, dataJSON)` 调用，支持 `__set_timeout__`、`request`、`response`、`__run_error__`。

### 4.4 事件流

脚本 → 宿主（`__lx_native_call__` 的 action）：

- `init`：`{ status, info?, errorMessage? }`。`info` 含 `id`、`sources`，每个 source 含 `type`、`actions`、`qualitys`。
- `request`：`{ requestKey, url, options }`，`options` 可含 `method/headers/body/form/formData/timeout/binary`。
- `cancelRequest`：`requestKey`。
- `showUpdateAlert`：`{ log, updateUrl, name }`（切片仅记录日志）。

宿主 → 脚本：

- `request`：`{ requestKey, data: { source, action, info } }`，由引擎在获取播放地址时发起。
- `response`：`{ requestKey, status, result?, errorMessage? }`，脚本完成 `request` 事件处理后的回传。
- `__set_timeout__`：定时器 id。

### 4.5 HTTP 行为

- 使用 `URLSession`，默认 UA 与 Android 版一致（`request.js` 中的 Chrome UA）。
- 支持 `GET/POST`，`form` 编码为 `application/x-www-form-urlencoded`，`formData` 传原样 body，`headers` 合并默认 UA。
- 非 binary：响应体先按 JSON 解析（失败保留文本），回传 `{ statusCode, statusMessage, headers, body }`。
- binary：响应体以 Base64 字符串回传，并由 JS 侧按需转换（切片内暂不依赖）。
- 每个 requestKey 对应一个可取消的 `URLSessionTask`；`cancelRequest` 立即取消。
- 宿主层对 `musicUrl` 调用设置 20 秒超时（对齐 Android `sendUserApiRequest`）。

### 4.6 取播放地址

1. 构造 `musicInfo` 与音质 `type`（切片固定 `128k`，若脚本不支持则由 UI 报错）。
2. 调用脚本 `on(EVENT_NAMES.request)` 处理链：宿主发送 `request` action。
3. 脚本返回字符串 URL（preload 校验必须 `^https?:` 且长度 ≤ 2048）。
4. 引擎解析 `result.data.url` 并返回给播放器。

### 4.7 脚本管理

- 内置默认脚本放入 app bundle，首启复制到 `Application Support/Sources/default.js`。
- 导入：`UIDocumentPicker` 选择 `.js`，校验可读与大小上限（≤ 8 MB），保存并记录元信息（文件名、导入时间）。
- 切片仅支持同时启用一个脚本；切换脚本时销毁旧 `JSContext` 并重建。

## 5. 播放引擎

- `AVAudioSession`：类别 `.playback`，`setActive(true)`；`Info.plist` 开启 `UIBackgroundModes = audio`。
- `AVPlayer`：切片只播放单曲；后续替换为队列。
- Now Playing：`MPNowPlayingInfoCenter` 写入标题、艺人、封面（若可获取）、时长、进度。
- 远程控制：`MPRemoteCommandCenter` 注册 `play/pause/togglePlayPause/nextTrack/previousTrack/changePlaybackPosition`。
- 事件处理：音频中断（来电等）、耳机拔出、路由变化；中断结束后按系统 `shouldResume` 恢复。
- 切片内 `next/previous` 在示例列表内切换。

## 6. UI 与数据流

- 歌单页（SwiftUI `List`）：显示内置示例歌曲，点击行触发「取 URL → 播放」。
- 播放状态：`PlayerViewModel` 持有当前歌曲、播放状态、进度、错误。
- 迷你播放器：固定在底部，显示封面/标题/播放暂停。
- 设置页：显示当前脚本、导入按钮、脚本加载状态与错误。
- 状态流：`LibraryView → SongRow tap → SourceEngine.musicURL(for:) → Player.load(url:) → 状态回写 ViewModel`。
- 错误呈现：脚本未加载、源不支持、取 URL 失败、URL 非法、播放失败，均以可读文案提示。

### 6.1 示例数据与默认脚本

- 示例歌曲放在 `Resources/sample_songs.json`，字段对齐 Android 版 `LX.Music.MusicInfo` 的必要子集：`id`、`name`、`singer`、`source`、`interval`、`meta`（含对应平台的 `hash`/`songmid`/`songId` 等）。实现时从现有数据准备，覆盖 `kw/tx/wy/kg/mg` 中至少 3 个平台。
- 默认脚本放在 `Resources/default-source.js`，取自 `/Users/hope_deng/works/mine/lx-music/source/source音源.js` 的副本（仅自用）。设置页可导入并替换为其他脚本。
- 切片不提供在线搜索，示例歌曲仅用于验证「musicInfo → 脚本 → URL → 播放」链路。

## 7. 数据与安全

- 脚本与设置存放在 app 沙盒 `Application Support`，不写入 `Documents`（避免被文件 App 暴露）。
- 不执行用户输入之外的远程代码；脚本仅来自用户主动导入或内置。
- 日志中不输出完整 URL 中的敏感参数与密钥。

## 8. 测试与验收

### 8.1 单元测试

- Base64 编解码与 `b642buf` 有符号字节输出。
- MD5：先 URLDecode 再计算，对比已知向量。
- AES：CBC-PKCS7 与 ECB-NoPadding，对比 Android 固定向量。
- RSA：NoPadding 加密，对比 Android 固定向量。
- JSC：preload 可加载，`lx_setup` 可调用，`inited` 事件可被宿主接收。

### 8.2 集成测试

使用 `/Users/hope_deng/works/mine/lx-music/source` 下至少 2 个脚本（推荐 `source音源.js`、`flower音源v1.0.0（支持5平台，只支持128k）.js`、`野花音源.js`）：

- 脚本能完成 `inited`，返回支持的 source/quality。
- 对示例歌曲能请求并得到合法 `http(s)` URL。

### 8.3 真机验收

- TrollStore 自签安装后启动不崩溃。
- 点击示例歌曲可播放。
- 切后台继续播放，锁屏显示 Now Playing 并能控制播放/暂停/切歌。

### 8.4 完成标准

- 上述单元测试通过。
- 至少一个真实脚本在模拟器能取到 URL。
- 真机能播放并具备后台与锁屏控制。
- 代码通过 SwiftLint（若启用）与无编译警告。

## 9. 风险与对策

- **脚本兼容性**：部分脚本依赖 `formData`、binary、或特殊 UA。对策：切片优先兼容 JSON/文本请求，遇到不兼容脚本记录并换用其他脚本验证。
- **JSC 线程安全**：所有 JS 调用必须串行化。对策：actor + 断言队列。
- **AES/RSA 细节差异**：Java 的 IV 补零、有符号字节、PKCS7 与 CommonCrypto 行为需逐项对齐。对策：用固定向量做单元测试。
- **后台播放限制**：需正确配置 background mode 与 `AVAudioSession`，否则切后台被挂起。对策：真机验证。
- **TrollStore 签名**：不涉及 App Store；Bundle ID 与 entitlements 保持简单。

## 10. 后续子项目

1. 数据层：歌单/收藏/历史/设置持久化、导入导出。
2. 完整页面：首页、搜索、歌单、排行榜、评论、歌曲详情。
3. 播放器页：歌词、进度、缓存、音质切源。
4. 同步、文件导入、主题、iOS 平台能力（文件 App、媒体库、通知）。

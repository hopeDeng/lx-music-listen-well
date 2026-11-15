# 原生 iOS 在线搜索与排行榜设计

- 日期：2026-11-15
- 状态：已确认，待实现
- 适用项目：`lx-music-ios`
- 前置：`2026-11-15-ios-vertical-slice-design.md`（纵向切片已完成）

## 1. 背景与目标

纵向切片已经打通「脚本音源取 URL → AVPlayer 播放」，但 App 内只有示例歌曲，用户无法发现真实内容。本阶段引入 Android 版内置音源（kw/kg/tx/wy/mg）的在线能力，先完成：

- 五平台歌曲搜索、歌单搜索
- 搜索联想、热搜榜、搜索历史
- 五平台排行榜榜单分类、榜单详情
- 歌单详情
- 全局播放队列与「播放全部」

目标是让 App 从「只能播放示例歌曲」变成「可搜索、可浏览榜单、可连续播放」。

## 2. 范围

### 2.1 包含

- 用 JavaScriptCore 复用 Android `src/utils/musicSdk` 的五平台实现（搜索、榜单、歌单、热搜、联想）。
- esbuild 打包 JS bundle 与 Swift 宿主 shim（HTTP、AES/RSA/MD5/SHA1、base64、pako、buffer）。
- 底部 `TabView`：音乐库 / 搜索 / 排行榜 / 设置。
- 搜索页、排行榜页、榜单详情页、歌单详情页。
- 全局播放队列：点击歌曲、播放全部、上一首/下一首、列表循环。
- 搜索历史持久化（`UserDefaults`）。
- 单元测试、JS 桥测试、手动集成验证。

### 2.2 不包含（后续阶段）

- 播放详情页、歌词、播放进度页
- 收藏、我的列表、最近播放
- 下载与缓存
- 评论、登录、同步
- 榜单「全部来源」聚合
- 搜索筛选/排序、歌手/专辑页
- 音质选择（播放继续沿用脚本音源当前逻辑）

## 3. 总体架构

```
SwiftUI 页面
  → SearchViewModel / LeaderboardViewModel / ...
    → OnlineSourceService（Swift async 门面）
      → MusicSDKRuntime（独立 JSContext）
        → music-sdk.js（打包后的 Android musicSdk）
          → 宿主 __httpFetch__ → HTTPClient → 网络
          → 宿主 __crypto__ → AESCipher/RSACipher/CryptoPrimitives
  → PlaybackController（全局队列）
    → ScriptSourceManager（脚本音源取 musicUrl）
    → PlayerEngine（AVPlayer）
```

### 3.1 模块划分

```
LxMusic/Core/OnlineSources/
  MusicSDKRuntime.swift        JSC 运行时、bundle 加载、宿主函数、请求桥
  MusicSDKRequestBridge.swift  requestKey 管理、超时、HTTP 回调
  OnlineSourceService.swift    Swift async 门面 + 聚合「全部来源」
  OnlineModels.swift           Board、SongListSummary、SearchPage
  OnlineSourceCache.swift      榜单/热搜内存缓存
LxMusic/Core/Playback/
  ScriptSourceManager.swift    当前脚本 runtime、init 状态、musicURL
  PlaybackController.swift     全局队列、上下首、循环、错误处理
LxMusic/Features/Search/
LxMusic/Features/Leaderboard/
LxMusic/Features/SongList/
LxMusic/Resources/music-sdk.js
Vendor/music-sdk/             从 Android 同步的源码 + shim 入口
Tools/music-sdk/              sync.sh、build.mjs、package.json
```

`LibraryViewModel` 拆分：脚本加载与取 URL 迁移到 `ScriptSourceManager`；示例列表数据留在 `LibraryViewModel`。

## 4. JS 复用与构建

### 4.1 源码同步

- `Tools/music-sdk/sync.sh` 从 `../lx-music-mobile` 复制：
  - `src/utils/musicSdk/**`
  - `src/utils/index.js` 中搜索/榜单需要的格式化函数（`formatPlayTime`、`decodeName`、`sizeFormate`）或整体复制
  - `src/utils/utils.js` 中 `toMD5`、`formatSingerName`
- 复制时保持 `src/utils/...` 相对目录结构不变，避免 musicSdk 内部 `../../index` 等相对导入失效；缺失的 `@/` 模块统一由 esbuild alias 提供。
- 同步后写入 `Vendor/music-sdk/android-commit.txt` 记录来源 commit。
- 首次同步后提交 vendor 源码，后续升级手动执行脚本。

### 4.2 shim 与打包

- entry：`Vendor/music-sdk/entry.js`，导出 `globalThis.__musicSdk__`：
  - `init()`、`searchSongs(source, keyword, page, limit)`、`searchSongLists(...)`
  - `boards(source)`、`boardSongs(source, boardId, page, limit)`
  - `songListDetail(source, id, page, limit)`
  - `hotSearch(source)`、`tips(source, keyword)`
  - 所有方法返回 Promise，结果由宿主桥序列化为 JSON。
- esbuild alias：
  - `@/utils/request` → 宿主 `httpFetch` 的 Promise 包装
  - `@/utils/nativeModules/crypto` → 宿主同步 crypto
  - `@/store/setting/state` → 固定音质设置对象
  - `react-native-quick-base64`、`react-native-quick-md5` → 宿主 base64/MD5
  - `buffer`、`pako` → npm 包打进 bundle
- 产物：`LxMusic/Resources/music-sdk.js`（预计 300–500KB），提交进仓库；Xcode 构建不依赖 Node。
- 开发命令：`cd Tools/music-sdk && npm install && npm run build`。

### 4.3 宿主桥协议

JS → Swift（同步）：

- `__crypto__(op, payloadJSON) -> JSON`
  - `md5(text)`、`sha1(text)`、`base64encode(bytes)`、`base64decode(text)`
  - `aesEncrypt(b64, keyB64, ivB64, mode)`、`aesDecrypt(...)`
  - `rsaEncrypt(b64, publicKeyPEM, padding)`
- `__httpFetch__(requestKey, url, optionsJSON)`：异步；完成后调用 JS 全局 `__httpResolve__(requestKey, errorMessage, responseJSON)`。
- 超时 20 秒；取消时清理 requestKey。

Swift 侧新增：

- AES-ECB-PKCS7 加解密（现有只有 CBC-PKCS7 与 ECB-NoPadding）
- SHA1
- `CryptoPrimitives.base64Decode`（现有编码只有 encode）

### 4.4 ATS

`Info.plist` 增加 `NSAppTransportSecurity.NSAllowsArbitraryLoads = true`，用于访问五平台 http 接口；仅个人使用场景，后续可收紧为域名白名单。

## 5. 数据模型

```swift
struct SearchPage<T: Decodable>: Decodable {
  let list: [T]
  let total: Int
  let page: Int
  let allPage: Int
  let limit: Int
  let source: String
}

struct Board: Codable, Identifiable, Equatable {
  let id: String
  let name: String
  let picUrl: String?
  let total: Int?
  let source: String
}

struct SongListSummary: Codable, Identifiable, Equatable {
  let id: String
  let name: String
  let author: String
  let picUrl: String?
  let total: Int?
  let description: String?
  let playCount: Int?
  let source: String
}
```

`MusicInfo` 扩展：

- 增加 `albumName: String?`、`picUrl: String?`
- `JSONValue` 增加 `.array([JSONValue])`、`.object([String: JSONValue])`，`anyValue` 对应 `[Any]`/`[String: Any]`，保证 `meta.qualitys` 不丢字段。

## 6. 页面与交互

### 6.1 导航

- `RootView`：`TabView` 四个 tab（音乐库/搜索/排行榜/设置）。
- `MiniPlayerView` 作为 TabView 的 `safeAreaInset(edge: .bottom)`，全局共享。

### 6.2 搜索页

- 搜索框、范围（单曲/歌单）、来源选择（全部 + 五平台）。
- 空关键词：搜索历史（20 条、去重、清空、单条删除）+ 热搜；「全部」按平台分组。
- 输入未提交：300ms 防抖联想；仅酷我有可用联想接口（其他平台已注释），「全部」模式不展示联想。
- 提交后列表：单曲显示歌名、歌手、专辑、时长、平台标签；歌单显示封面、标题、作者、曲目数。
- 无限滚动分页；加载/空/错误（重试）状态。
- 历史存 `UserDefaults`。

### 6.3 排行榜

- 来源 Picker（无「全部」）。
- 榜单 2 列网格：封面、名称、更新时间（接口有则显示）。
- 点击进详情：头部 + 歌曲列表 + 播放全部 + 分页。
- 榜单列表按来源内存缓存（本次运行）。

### 6.4 歌单详情

- 头部：封面、名称、作者、简介、曲目数。
- 歌曲列表 + 播放全部 + 分页。

### 6.5 播放

- 点击单曲：当前已加载列表成为队列，从该曲开始。
- 播放全部：从第一首开始。
- 当前曲目在列表中高亮。
- 队列默认列表循环。
- 取 URL 失败/脚本不支持平台：弹错误并停在该曲，不自动跳过。
- 封面使用 `AsyncImage`；无第三方 UI 库；适配深色模式。

## 7. 播放队列设计

```swift
@MainActor
final class PlaybackController: ObservableObject {
  @Published private(set) var queue: [MusicInfo] = []
  @Published private(set) var currentIndex: Int?
  @Published private(set) var current: MusicInfo?

  func play(_ songs: [MusicInfo], startingAt index: Int) async
  func playAll(_ songs: [MusicInfo]) async
  func playNext() async
  func playPrevious() async
}
```

- `PlayerEngine` 保持纯播放职责；自动播放结束回调交给 `PlaybackController.next()`。
- `ScriptSourceManager` 负责脚本 runtime、`InitInfo`、`musicURL(source:musicInfo:quality:)`，供 `PlaybackController` 与设置页共用。
- 队列为空时上/下一首不执行；单曲也循环到自身。

## 8. 错误处理

- 网络失败：页面显示错误状态，可重试；「全部」搜索单平台失败不阻断其他平台。
- 分页失败：保留已加载数据，底部显示重试。
- 解析失败：抛出带 source 与接口名的错误，日志记录。
- JS 初始化失败：搜索/排行榜页显示「内置音源初始化失败」+ 重试按钮。
- 播放失败：`PlaybackController` 暴露 `errorMessage`，界面弹窗，不自动跳过。
- 缓存：榜单与热搜仅在内存缓存；下拉刷新强制重新请求。

## 9. 测试

- 加密向量（Node/Android 生成，Swift 断言）：
  - AES-CBC-PKCS7、AES-ECB-PKCS7 加解密
  - MD5、SHA1、base64 编解码
  - kg `signatureParams`、tx `zzcSign`、wy `weapi`
- JS 桥：注入 mock `httpFetch` 返回五平台 fixture，断言搜索、榜单、歌单解析出的关键字段（id/hash/songmid、singer、interval、source、meta）。
- Swift：`SearchPage` 解码、分页合并去重、`PlaybackController` 队列行为（播放全部、上下首、循环、失败停止）。
- 手动集成：真机/模拟器真实网络，五平台各搜索一个关键词、各榜单取前 3 首播放。

## 10. 验收标准

- 五平台搜索（单曲 + 歌单）可用，分页与「全部」聚合正常。
- 热搜、搜索历史、联想可用。
- 五平台榜单分类与榜单详情可用，可播放全部。
- 歌单详情可播放。
- 全局队列的点击播放、播放全部、上/下一首、循环正常。
- 单元测试全部通过；新 ipa 可安装并后台播放。
- 播放失败的提示清晰，不出现静默失败。

## 11. 风险与缓解

| 风险 | 缓解 |
| --- | --- |
| Android 源码更新导致漂移 | `sync.sh` + 记录同步 commit |
| 平台风控/接口变更 | 与 Android 同步升级；单平台失败隔离 |
| JSC 体积与初始化耗时 | 首次进入搜索/榜单懒加载；初始化失败可重试 |
| JS/Swift 异步桥泄漏 | requestKey 超时清理；JSContext 主线程访问 |
| 播放依赖脚本音源 | 平台标签 + 设置页支持平台提示 + 明确错误 |
| ATS 全放开的安全问题 | 仅个人使用；后续收紧域名白名单 |

## 12. 交付顺序（供实现计划拆分）

1. 加密补齐与测试向量（AES-ECB-PKCS7、SHA1、base64 decode）。
2. vendor 同步、shim、esbuild 打包、JSC `MusicSDKRuntime` 跑通一个接口（kw 搜索）。
3. 五平台搜索/榜单/歌单/热搜/联想门面与模型。
4. `ScriptSourceManager` 拆分 + `PlaybackController` 全局队列。
5. TabView 与搜索页。
6. 排行榜页与榜单详情。
7. 歌单详情。
8. 设置页平台支持展示、错误完善、全量测试与 ipa。

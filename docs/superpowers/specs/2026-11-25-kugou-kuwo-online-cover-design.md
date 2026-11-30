# 酷狗/酷我在线歌曲列表封面懒加载设计

**日期：** 2026-11-25

**目标：**
- 修复酷狗（kg）和酷我（kw）在线歌曲列表中每首歌只显示占位图、不显示封面图片的问题。
- 覆盖搜索、排行榜、歌单详情、我的列表等所有经 `OnlineListView` / `LibrarySongRow` 渲染的歌曲列表。
- 只解析可见行且无封面的歌曲，缓存结果，避免一次为整歌单发起大量封面请求。
- 完成后 TDD 验证、全量测试、重建巨魔 IPA，并让系统睡眠。

## 背景与根因

- 酷狗/酷我列表接口在多处直接把歌曲对象的封面写成 `img: null`：
  - `Vendor/music-sdk/src/utils/musicSdk/kg/musicSearch.js:58`
  - `Vendor/music-sdk/src/utils/musicSdk/kg/leaderboard.js:137`
  - `Vendor/music-sdk/src/utils/musicSdk/kg/songList.js:914`
  - `Vendor/music-sdk/src/utils/musicSdk/kw/musicSearch.js:92`
  - `Vendor/music-sdk/src/utils/musicSdk/kw/songList.js:444`
  - 酷我排行榜在 `Tools/music-sdk/entry.js:51` 的运行时覆盖中也写成 `img: null`，覆盖掉 Vendor 原本的 `img: item.pic`。
- Swift 侧只从 `img` / `picUrl` 读取封面：
  - `LxMusic/Core/OnlineSources/OnlineModels.swift:20`：`picUrl = (raw["img"] ?? raw["picUrl"])?.stringValue`
- `JSONValue.null` 是“存在但为 null”的值，`??` 不会因为 `.null` 回退到 `picUrl`。即便返回对象同时带 `img: null` 和有效 `picUrl`，当前写法也取不到封面。
- `CoverImage` 只有拿到非空 URL 才会 `AsyncImage` 加载；`LibrarySongRow.swift:35` 传入 `song.picUrl`，为空时只显示渐变占位图。
- JS SDK 已有封面能力但未接入在线列表：
  - 酷狗：`Vendor/music-sdk/src/utils/musicSdk/kg/pic.js:4`
  - 酷我：`Vendor/music-sdk/src/utils/musicSdk/kw/pic.js:4`
  - JS 分发层支持 `module === "root"`：`Tools/music-sdk/entry.js:73`
- 网易云列表接口本身给每首歌返回 `img: item.al.picUrl`，所以同一个 Swift 映射链路在网易云正常。

## 已确认决策

- 范围：全部在线歌曲列表；通过 `OnlineListView` 和 `LibrarySongRow` 一次性覆盖搜索、排行榜、歌单详情、我的列表。
- 方案：行级懒加载解析；不批量预取整歌单，不修改 JS SDK bundle，不修改上游 Vendor 音源代码。
- 解析器只处理 `kg` / `kw`；其他来源保持现状。
- 封面解析失败时静默保留占位图，不弹错误、不阻塞播放或滚动。
- 保持前一轮“库内原生行”视觉和交互不变，不恢复旧在线行、多选栏或外抛菜单。
- 保留用户手动修改：
  - `LxMusic/Features/Player/NowPlayingView.swift` 中黑胶阴影 `radius: 3, x: 0, y: 0`。
  - `LxMusic/Resources/lang/en-us.json` 的 `app_name: "Listen Well"`、`app_name_suffix: "LX"`。
  - `LxMusic/Resources/lang/zh-cn.json` 的 `app_name: "动听音悦"`、`app_name_suffix: "洛雪"`。
  - `LxMusic/Resources/lang/zh-tw.json` 的 `app_name: "動聽音悅"`、`app_name_suffix: "洛雪"`。
- 不执行 `git add` / `git commit`。
- 当前防睡眠 PID 为 `1152`；任务完成后重建 IPA 并睡眠。

## 架构与组件设计

### OnlineSong 封面字段回退

- 修改 `LxMusic/Core/OnlineSources/OnlineModels.swift`：
  - 不再使用 `(raw["img"] ?? raw["picUrl"])?.stringValue`。
  - 改为逐个读取字符串值：
    - `raw["img"]?.stringValue`
    - `raw["picUrl"]?.stringValue`
    - `raw["pic"]?.stringValue`
    - `raw["cover"]?.stringValue`
  - 第一个非空字符串作为 `picUrl`。
- 这样 `img: null` 不再阻断其他有效封面字段。

### OnlineCoverResolver

- 新增 `LxMusic/Core/OnlineSources/OnlineCoverResolver.swift`。
- 定义协议 `OnlineCoverResolving`：
  - `func url(for song: MusicInfo) async -> String?`
- 定义 `@MainActor final class OnlineCoverResolver: OnlineCoverResolving`：
  - 持有 `MusicSDKCalling`。
  - `url(for:)` 只处理 `song.source == "kg" || song.source == "kw"`。
  - 若 `song.picUrl` 已有非空值，直接返回该值，不调用 JS。
  - 调用 `sdk.call(source: song.source, module: "root", method: "getPic", arguments: [payload])`。
  - 将返回的 JSON 字符串解码为 `JSONValue`，取 `stringValue`，只接受以 `http://` 或 `https://` 开头的 URL。
  - 失败、超时、空结果、非字符串结果都返回 `nil`。
- 参数构造：
  - 以 `MusicInfo.legacyObject` 为基础。
  - 酷我需要 `songmid`。
  - 酷狗需要 `songmid`、`albumId`、`hash`、`singer`、`name`。
  - 酷狗 `Vendor/.../kg/pic.js:24-25` 在 32 位 `songmid` 时读取 `audioId.split('_')[0]`；当前在线数据通常没有 `audioId`，因此解析器在 `songmid.count == 32` 且缺少有效 `audioId` 时，补一个由 `songmid` 取 `_` 前缀得到的 `audioId`，避免 JS 侧读取不存在字段而抛错。
- 缓存与去重：
  - 缓存 key 由 `source`、`id`、`songmid`、`hash` 中可用值组成。
  - 同时缓存成功 URL 和失败 `nil`，避免滚动时重复请求。
  - 相同 key 的并发请求复用同一个 `Task`，避免同一行多次触发时重复调用。
  - 使用内部 actor 或锁保护缓存，不把网络等待放到主线程阻塞。

### 环境注入

- 新增 `OnlineCoverResolverEnvironmentKey`，默认值是 no-op 解析器，保证没有注入依赖的预览和测试不会崩溃。
- `AppContainer` 新增 `coverResolver`：
  - 正常构造器复用创建好的 `runtime`，与 `onlineService` / `lyricService` 共用同一个 SDK 实例。
  - 预览构造器使用隔离的 no-op 或 `UnavailableMusicSDK`，不触碰真实 JS SDK 或网络。
- `LxMusicApp.swift` 的 `WindowGroup` 注入：
  - `.environment(\.onlineCoverResolver, container.coverResolver)`

### CoverImage 懒加载

- 在 `LxMusic/DesignSystem/Components.swift` 的 `CoverImage` 增加可选 `resolveURL: (() async -> String?)?`。
- `CoverImage` 增加 `@State private var resolvedURL: String?`。
- 显示 URL 优先级为 `url ?? resolvedURL`。
- 当 `url` 为空且存在 `resolveURL` 时，用 `.task(id: seed)` 调用解析器，并在任务未取消时写回 `resolvedURL`。
- 已有 URL 时不调用解析器，不改变现有封面加载行为。

### LibrarySongRow 接入

- `LibrarySongRow.swift:35` 从：
  - `CoverImage(url: song.picUrl, size: 46, radius: 10, seed: song.id)`
- 改为传入解析器闭包：
  - `resolveURL` 仅在 `song.picUrl` 为空或空白字符串时提供。
  - 闭包调用环境中的 `onlineCoverResolver.url(for: song)`。
- 不改变行高、字号、颜色、菜单、点击行为；只补封面 URL 来源。

## 文件范围

- 修改：`LxMusic/Core/OnlineSources/OnlineModels.swift`
- 新增：`LxMusic/Core/OnlineSources/OnlineCoverResolver.swift`
- 修改：`LxMusic/App/AppContainer.swift`
- 修改：`LxMusic/App/LxMusicApp.swift`
- 修改：`LxMusic/DesignSystem/Components.swift`
- 修改：`LxMusic/Features/Library/LibrarySongRow.swift`
- 新增或修改测试：`LxMusicTests/OnlineCoverResolverTests.swift`
- 修改测试：`LxMusicTests/OnlineModelsTests.swift`、`LxMusicTests/PreviewCoverageTests.swift` 或相关守卫测试
- 不改：`LxMusic/Resources/music-sdk.js`、`Vendor/music-sdk/**`、`Tools/music-sdk/**`

## 测试策略

- 采用 TDD：先写失败测试，确认 RED，再实现，最后 GREEN 与全量验证。
- 新增/更新测试覆盖：
  - `OnlineSong` 遇到 `img: null` 时继续回退到 `picUrl` / `pic` / `cover`。
  - 酷我歌曲无封面时解析调用 `root.getPic`，并把 JSON 字符串结果转成有效 URL。
  - 酷狗 32 位 `songmid` 时补 `audioId`，避免 JS `getPic` 读取不存在字段。
  - 同一歌曲并发或重复解析只调用一次 SDK；失败结果也被缓存。
  - 非 `kg` / `kw` 来源不会调用 `getPic`。
  - 环境默认值是 no-op，预览/单元测试不依赖真实 SDK。
  - `LibrarySongRow` 仍使用原生库内封面行，且仅在无封面时接解析器。
- 全量测试应通过；若新增测试数量变化，以实际总数为准，要求 0 failures。

## 验证与交付

- 目标测试 RED → GREEN。
- 全量 `xcodebuild test` 通过。
- simulator build 通过。
- 按 README 流程重建未签名 arm64 IPA：`DongTingYinYue-unsigned.ipa`。
- `unzip -tq` 校验 IPA。
- 核对用户手改仍保留。
- 停止 PID `1152` 对应的 `caffeinate`，任务完成后执行睡眠。

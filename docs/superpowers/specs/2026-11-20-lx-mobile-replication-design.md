# 复刻 lx-music-mobile 到 iOS —— 设计文档

日期：2026-11-20
状态：已裁定，进入实施
目标：将 `lx-music-mobile`（React Native Android v1.9.2）的**界面、交互、功能**完整复刻到 iOS 原生应用。

## 1. 方案裁定

**保留 `lx-music-ios` 的 Core 层，重写 Features/DesignSystem UI 层。**

勘察结论（详见两份子代理报告）：
- `lx-music-ios` 实际状态远好于「未完成、bug 多」的预期：零第三方依赖、MVVM+协议注入、204 个单测、可编译、已真机打包。最难的资产——**用 JavaScriptCore 复用 Android musicSdk 的管线**（`Core/OnlineSources` + `Vendor/music-sdk` + `Tools/music-sdk` esbuild）、Crypto 三件套、播放引擎、歌词解析、各 Store——已完成且经测试验证。
- 真正差距有二：① 现有 UI 是**自创网易云风格**（无 Tab、发现页、账号绑定），并非 lx-music-mobile 复刻；② user-api 兼容面窄（缺 `pic` action 与 buffer/zlib/randomBytes/AES解密）。

**推倒重写会丢弃 5 天已验证的核心管线与 200+ 测试，收益为负。** 故保留 Core，逐屏对照 lx-music-mobile 重做 UI 层，并按需增量扩展 Core。

### 平台适配（iOS 无法 1:1 的项）
| Android 特性 | iOS 处理 |
|---|---|
| 桌面歌词（悬浮窗） | iOS 无全局悬浮窗 → **裁剪**，保留锁屏/播放页歌词 |
| SAF 文件选择 | 系统「文件」选择器（`UIDocumentPicker`，已有） |
| QuickJS user-api 线程 | JavaScriptCore（已有 `SourceRuntime`），补齐兼容面 |
| 通知栏封面/蓝牙歌词 | `MPNowPlayingInfoCenter` + 远程控制（已有） |
| 下载管理 Tab | mobile 本身已停用 → 保留长按「下载到本地」（已有） |
| 横屏双布局 | 首版仅竖屏（与现工程一致），横屏进 Backlog |

### 现有「自创功能」处置（范围纪律）
lx-music-mobile **没有**发现页（每日推荐/私人漫游/猜你喜欢）、账号绑定、远程备份同步。为忠实复刻：
- 发现页/账号绑定 UI **下线**（代码暂留，导航不再可达；后续 Sprint 清理）。
- 同步以 **lx 官方协议（WebSocket+连接码）客户端**为准；legacy 远程备份曾作为可选保留（S7 已移除），不作为主同步。

## 2. 复刻范围（需求锚点）

以 Android 源码为权威规格，五个关键锚点必须对齐：
1. **OnlineList 通用列表组件**（序号/音质徽章/音源徽章/歌手·专辑/时长/⋮菜单/多选模式）。
2. **defaultSetting.ts 全量设置键**（91 行，10 分组）。
3. **5 音源协议**（kw/kg/tx/wy/mg 的 search/tip/hot/leaderboard/songList/lyric/pic/comment）——Core 已复用。
4. **user-api 脚本沙箱**（musicUrl/lyric/pic 三 action + 完整 utils）。
5. **.lxmc gzip JSON 格式**与桌面端互通 + 备份恢复 + lx 同步。

### 导航结构（复刻核心）
- **侧边抽屉 Drawer**（可设左/右）+ **横向分页 PagerView**，5 Tab：`搜索 nav_search / 歌单 nav_songlist / 排行榜 nav_top / 我的列表 nav_love / 设置 nav_setting`。记住上次 Tab。
- 底部常驻 **迷你播放条 PlayerBar**：封面、歌名/歌手、上一曲/播放暂停/下一曲、播放模式小图标、底部细进度条可拖动 seek。
- push 页面：**PlayDetail**（封面/歌词双页 PagerView）、**SonglistDetail**、**Comment**（热门/最新）。
- Overlay：首次启动用户协议 PactModal、更新日志 VersionModal、同步模式 SyncModeModal。

### 播放核心增强（Core 扩展）
- **5 播放模式**：listLoop（默认）/random/list（播完停）/singleLoop/none。现仅 3 种，需补 `list`、`none`。
- **音质降级链**：优先音质 → `['flac24bit','flac','320k']` 逐级降级 → 128k；URL 缓存；失败自动换源重试。
- **随机已播列表 playedList**（可自动清空重新参与随机）；「下一曲播放」插队；playInfo（列表id+索引）持久化。
- **定时关闭**（可选「播完当前再退出」）；**倍速 0.6–2.0x**（歌词同步变速）；音量 0–1 持久化；播放进度记忆。
- 歌词：翻译 tlrc / 罗马音 rlrc / S2T 繁体 / 逐字（kw decodeLyric、tx QRC，进 Backlog）；歌词进度微调、字号、对齐。

### 我的列表（复刻）
- 列表导航：**试听列表 default / 收藏 love / 用户自建 / 当前播放队列 ActiveList**。
- 列表管理：新建/重命名/排序/去重/导入/导出/删除/调整位置/关联本地文件夹。
- 歌曲菜单：播放/下一曲播放/收藏到…/移动到…/调整位置/**换源**（跨源同名匹配）/复制歌名/编辑本地元数据/删除/不喜欢。
- 多选模式（单选/区间/全选/批量播放/下一曲播放/收藏）；列表内搜索；滚动位置记忆。

### 主题 / i18n / 设置
- **16 套内置主题**（themes.ts，每套 ~250 语义色 token），跟随系统亮/暗（分别记 lightId/darkId），动态背景/字体阴影/隐藏暗色背景。**移植策略**：Node 脚本把 themes.ts 转 JSON 资源，Swift `Theme` 模型按 token 查色。
- **i18n**：zh-cn/zh-tw/en-us（lang JSON），默认跟随系统可手动指定。移植为 Swift i18n。
- **设置 10 分组**：基本/播放/桌面歌词(裁剪)/搜索/列表/同步/备份与恢复/其他/软件更新/关于。全量键见 defaultSetting.ts。

### 数据与同步
- 列表导入/导出 `.lxmc`（gzip JSON，兼容 .json/.bin）；备份恢复（全部/列表/设置分开）。
- **lx 同步客户端**：WebSocket + 连接码鉴权，连桌面版/独立服务端，同步列表+不喜欢规则，merge 模式，历史地址。
- 不喜欢规则（`歌名@歌手`/`歌名`/`@歌手`）；错误日志；Deep link `lxmusic://`（进 Backlog）。

## 3. 架构

- **最低 iOS 16.0**（用 `NavigationStack`/`TabView` 现代 API；现 15.0 升级）。模拟器 18.6 可用。
- 保留 MVVM + 协议注入（`AudioPlaying`/`SourceURLProviding`/`MusicSDKCalling`）。
- 新增 `DesignSystem/LxTheme`（token 查色）、`LxI18n`、`LxSettings`（全量键模型）、`Navigation/DrawerTabShell`。
- UI 层逐屏对照 Android `src/screens` 与 `src/components` 重做；Core 原样保留 + 按需扩展。
- 状态：沿用 Store + Combine/`@Published`；设置/主题/i18n 为全局环境对象。

## 4. 敏捷 Sprint 分解（每 Sprint 独立可构建/可验证/可回退）

- **S1 地基**：iOS16 升级；主题 JSON 移植 + LxTheme；i18n 移植；LxSettings 全量键模型；导航壳（Drawer+5Tab+PlayerBar）骨架。验收：构建+模拟器启动，5 Tab 可切换、主题/语言即时生效。
- **S2 搜索 + OnlineList**：通用列表组件（徽章/多选/歌曲菜单）、搜索页（音源切换/类型/联想/热搜/历史）。
- **S3 歌单 + 排行榜**：歌单广场（分类/排序）、SonglistDetail、排行榜（榜单+歌曲）、收藏整单。
- **S4 我的列表**：列表导航/管理（新建/重命名/排序/去重/导入导出.lxmc/删除/位置）、歌曲菜单（换源/移动/编辑）、多选、列表搜索。
- **S5 播放详情 + 播放核心**：PlayDetail（封面/歌词双页/控制/设置弹窗）、5 播放模式、音质降级链、playedList、定时关闭、倍速/音量/歌词微调。
- **S6 设置全量 + user-api**：10 分组设置 UI、user-api 管理（本地/URL 导入/多脚本/启用）、SourceRuntime 补 pic/buffer/zlib/randomBytes/AES解密。
- **S7 评论/同步/备份/收尾**：Comment 页、lx 同步客户端、备份恢复、不喜欢规则、Pact/Version Modal、缺陷清扫、下线自创功能。

每 Sprint：逻辑层 TDD，UI 层构建+模拟器启动+截图验证；结束全量测试+打包 IPA+回顾。未完成项进 Backlog 不阻塞交付。

## 5. 测试与验证
- Core 扩展先写单测（沿用 LxMusicTests，现 204 用例）。
- 每 Sprint `xcodebuild build` + 模拟器安装启动 + `simctl io screenshot` 截图对照 Android。
- 真机按键/画面最终验证由用户手动（代理出验证清单）。

## 6. 风险
- 主题 token 数量大（16×250）→ 用脚本生成 JSON，避免手抄出错。
- user-api 第三方脚本（flower 系）依赖 buffer/zlib → S6 补齐前播放可能受限，内置 default-source 仍可用。
- lx 同步协议需对照 `plugins/sync/client` 精确实现鉴权/快照。
- 工作量大 → 严格 Sprint 边界，每步可回退，Backlog 诚实记录。
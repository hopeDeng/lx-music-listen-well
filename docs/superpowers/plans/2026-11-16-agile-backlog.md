# iOS UI 重构敏捷 Backlog

日期：2026-11-16
模式：短迭代（每个 Sprint 独立可交付、可安装、可回退）

## 流程

1. 每个 Sprint 开始前确认范围与验收标准。
2. 逻辑层先写测试（TDD），UI 层以构建 + 模拟器启动验证。
3. Sprint 结束：全量测试、模拟器安装启动、打包 `LxMusic-unsigned.ipa`、记录回顾。
4. 未完成项进入 Backlog，不阻塞已交付功能。

## Sprint 1（已完成）

目标：修复底部导航，交付原移动端结构的播放页与歌词。

- [x] MiniPlayer 移入各 Tab 内容的 `safeAreaInset`，播放时 TabBar 可见。
- [x] 设计系统：主题色 `#EC4141`、`CoverImage`、`Chip`、`PrimaryButton`、`SectionHeader`、`EmptyStateView`。
- [x] MiniPlayer：封面、歌名/歌手、播放/暂停、下一首、顶部进度线、点击进入播放页。
- [x] 全屏播放页：模糊封面背景、黑胶旋转、封面/歌词切换、进度拖动、上一首/播放暂停/下一首、循环模式、播放队列。
- [x] 歌词：自定义音源优先、内置 musicSdk 回退、LRC 解析、翻译合并、滚动高亮、点击跳转。
- [x] 测试：新增 25 个用例，全量 112 个通过。
- [x] 产物：`LxMusic-unsigned.ipa` 466K。

### 回顾

- 歌词链路复用了 `legacyObject`，与播放 URL 的旧格式契约一致，避免再次出现「歌曲 ID 不存在」。
- `SourceRuntime` 的 pending 请求改为枚举，后续新增 action（pic 等）可直接扩展。
- 未做逐字歌词（lxlyric）与歌词拖动浏览，进入 Backlog。

## Sprint 2（已完成）

搜索页重构（参考网易云 9.6.22）：

- [x] 胶囊搜索框（放大镜/清除/取消）、平台横向 chips、顶部固定，结果区域独立滚动。
- [x] 空态：搜索历史标签流（可清空）+ 热搜排名列表（前三红色高亮）。
- [x] 联想列表（酷我 tipSearch，防抖，点击直接搜索）。
- [x] 结果：单曲/歌单分段；单曲行封面 + 歌名/歌手/专辑 + 来源标签 + 当前播放高亮；歌单双列网格 + 分类入口。
- [x] 加载中/空结果/错误 alert 统一；分页「加载更多」。
- [x] `SongListDetailView`/`BoardDetailView`/`SongListCategoryView` 切换到 `SongRowView`/`SongListRowView`，删除旧组件。

### 回顾

- `SearchViewModel.reset()` 统一取消行为，避免残留结果。
- 平台 chips 与排行榜复用 `SearchViewModel.platforms` 名称映射，后续可抽公共配置。

## Sprint 3（已完成）

歌单与歌曲列表：

- [x] 歌单分类横向标签 chips + 双列歌单网格 + 分页。
- [x] 歌单详情头图（红色渐变 + 首曲封面）、标题/歌曲数、播放全部。
- [x] 榜单详情同款头图 + 播放全部。
- [x] 统一 `SongRowView`：序号、封面、当前播放高亮、来源标签、加载态。
- [ ] 更多菜单（下一首播放/收藏）进入 Backlog。

## Sprint 4（已完成）

排行榜、音乐库、设置：

- [x] 排行榜平台 chips + 渐变图标榜单卡片。
- [x] 音乐库统一行样式（封面/歌名/歌手/当前高亮/加载态）+ 空态。
- [x] 设置页音源状态（已就绪/异常）、导入入口、关于分组。
- [ ] 音乐库「最近播放/收藏」分组进入 Backlog。

## Sprint 2–4 交付记录

- 全量测试 112 个通过。
- 模拟器安装启动验证通过（进程存活）。
- 产物：`LxMusic-unsigned.ipa` 506K，sha256 `e4fb476c629be6aa2442928531f5f39e8e383cc20630133075468dd0f5a4d825`。

## 缺陷修复

- 播放音质按歌曲 `_qualitys` 与音源声明音质求交集选择（优先 128k），避免无 128k 的歌曲请求 128k 导致「未获取到有效播放链接」；无可用音质时提示「当前音源无法提供该歌曲的可用音质」。
- 新增 `SourceRuntimeError.qualityUnavailable` 与 `ScriptSourceManager.selectQuality`，补充 6 个测试。

- 搜索切换平台/单曲歌单模式后自动重新发起请求（`SearchViewModel.selectSource/selectMode`）。
- kw 搜索在 JSC 报 `invalid group specifier name`：`objStr2JSON` 使用了 lookbehind，改为等价的 lookahead + 捕获组替换（sync.sh 补丁）。
- wy 搜索失败：eapi 使用 `AES/ECB/NoPadding` 且明文非 16 对齐；改为 `AES/ECB/PKCS7Padding`，同时修正 iOS 原生 AES/RSA 对 base64 输入多做了一次编码的语义偏差。
- tx 歌单搜索 `max retry`：接口返回体含被截断的 UTF-8 字节，`HTTPClient` 严格 UTF-8 解码失败导致 body 为空；改为 `String(decoding:as:)` 容错解码。
- 补充测试：ECB PKCS7 向量、非法 UTF-8 解码、平台/模式切换重新搜索，全量 123 个通过。

- 酷我飙升榜等榜单详情报 `aes encrypt failed`：上游 `wbdCrypto` 对非 16 字节对齐的明文使用 ECB NoPadding，服务端会拒绝任意填充。改用无需加密的 `kbangserver.kuwo.cn/ksong.s` 老接口，在 `Tools/music-sdk/entry.js` 中覆盖 `kw.leaderboard.getList`（从 `param` 取 `MUSIC_<rid>` 作为 hash，从 `formats` 推导音质）。
- 咪咕/酷狗播放地址失败：内置音源脚本的公共服务器 `43.248.185.248:9763` 已不可达（连接超时）。设置页新增「内置音源服务器」地址/Key 配置，可指向自建的 LX Music API Server；HTTP 传输错误现在会带上 URL 与错误码，便于定位。
- 补充测试：HTTP 传输错误信息、内置音源服务器覆盖（含引号转义），全量 127 个通过。

## 长期 Backlog

- 歌单持久化与收藏。
- 歌词逐字/拖动浏览、桌面歌词（iOS 不可用则跳过）。
- 下载与离线播放。
- 主题切换（浅色/深色/跟随系统）。
- 本地音乐导入。

---

# 复刻 lx-music-mobile（2026-11-20 起）

设计：`docs/superpowers/specs/2026-11-20-lx-mobile-replication-design.md`。
裁定：保留 Core（JSC musicSdk 管线/播放/歌词/Store），重写 Features/DesignSystem 逐屏复刻 Android v1.9.2。

## 复刻 Sprint 1（地基，已完成）

计划：`2026-11-20-sprint1-foundation.md`。

- [x] iOS 部署目标升 16.0。
- [x] 主题移植：`Tools/theme-export/export.mjs` → `Resources/themes.json`（16 主题×232 token）；`LxThemeModel` 复刻 buildActiveThemeColors（rgb/rgba/hex/var 解析+语义派生），5 单测。
- [x] i18n 移植：`Resources/lang/{zh-cn,zh-tw,en-us}.json`（folder reference 保留子目录）+ `LxI18n` 插值，4 单测。
- [x] 全量设置模型 `LxSettings`：53 个非 desktopLyric 键逐键对齐 defaultSetting.ts + 新年皮肤逻辑，3 单测。
- [x] `LxThemeManager` 装配进环境；旧静态 `LxTheme` 桥接活动主题（nonisolated 快照+green 兜底）。
- [x] 导航壳 `Navigation/{DrawerTabShell,DrawerMenu,LxPlayerBar}`：抽屉（左/右可设）+5Tab 横向分页+底部 PlayerBar（进度 seek）；记住上次 Tab；下线发现页/账号入口。
- 全量 216 测试通过；模拟器多截图验证（壳/抽屉左右/PlayerBar/seek/PlayDetail/队列）；unsigned IPA 2.3M。
- 提交：33431ae、be3e752、8e79863、f24ac41、6bab26e、dd2eb98、8c2c0f7。

### 回顾
- 主题/i18n/设置用「脚本导出 JSON + Swift 复刻派生逻辑」移植，保真且可维护。
- 旧 LxTheme 静态 API 桥接活动主题，使现有视图零改动继续编译，平滑迁移。
- S1 各 Tab 暂映射旧视图，S2–S6 逐屏替换为复刻版。

## 复刻后续 Sprint（各自单独成计划）
- S2 搜索+OnlineList 通用列表（徽章/多选/歌曲菜单）。
- S3 歌单广场+SonglistDetail+排行榜。
- S4 我的列表（列表管理/换源/多选/.lxmc 导入导出）。
- S5 播放详情+播放核心（5 模式/音质降级链/playedList/定时/倍速）。
- S6 设置全量 10 分组+user-api 兼容补齐（pic/buffer/zlib/randomBytes/AES解密）。
- S7 评论/lx 同步客户端/备份恢复/不喜欢规则/Pact/Version Modal/收尾。

## 复刻 Polish Backlog
- 应用显示名「动听音悦」→「洛雪音乐」（对齐 Android 品牌）。
- 横屏双布局（Android 有 Vertical/Horizontal 两套）。
- 抽屉头部品牌图标/文案对齐 Android。
- 歌单详情播放全部：S3 直接播已加载列表；Android setTempList+后台拉全量替换优化记 S5（对照 listAction.ts handlePlay）。
- 收藏歌单自动更新跟踪：Android syncSourceList/listUpdateInfo（重复收藏确认更新已实现，源歌单变更自动跟踪待补）。

## 复刻 Sprint 2（搜索+OnlineList，已完成）

计划：`2026-11-20-sprint2-search-onlinelist.md`。

- [x] T1 徽章判定+多选区间 TDD：`LxSongBadge`（24bit/SQ/HQ 判定）、`MultiSelectModel`（闭区间/全选反选），7 单测。
- [x] T2 OnlineList 通用组件：`OnlineListView/OnlineSongRow/SongMenuSheet/MultipleModeBar`（行高54无封面、序号38宽、纯文字徽章9号、多选底栏40、⋮菜单7项、分页 footer）。
- [x] T3 搜索页重建：音源下拉 Menu（alias/real 源名）、歌曲/歌单 tab 下划线、联想浮层 debounce500 行高36、空态热搜/历史胶囊（长按单删+橡皮擦清全部）、单曲 OnlineListView/歌单网格卡片。
- [x] T4 接入导航壳：DrawerTabShell 搜索 Tab 装配与 T3 新 init 一致（viewModel/playback/songListService），零改动通过编译；模拟器端到端验证+全量测试+IPA。
- [x] T5 修复 S2 三缺陷（⋮字形/音质徽章/长按多选）：`OnlineSongRow` ⋮ 改 `Text("⋮")`（16号 c-350，SF Symbol 无 `ellipsis.vertical`）；`LxQualityBadge.from` 兼容 `_qualitys`/`_types`（实证 kw musicSearch 返回 `_types:{flac:{size},320k:{size},128k:{size}}`，无 `_qualitys`），补 8 单测；行手势改 `LongPressGesture.exclusively(before: TapGesture)` 互斥，长按不再落穿播放。全量 231 测试通过；XCUITest 真实交互复验（kw 搜索 love）：/tmp/s2-fix-results.png（每行 SQ/HQ 徽章+⋮可见）、/tmp/s2-fix-multi.png（长按第2行→选中高亮+底栏单选/区间/全选/取消，未播放）、s2-fix-multi2.png（多选点击切换选中不播放）、s2-fix-tapplay.png（退出多选后点击触发播放）。
- 全量 223 测试通过；unsigned IPA 2.4M（DongTingYinYue-unsigned.ipa）。
- 截图（iPhone 16 Pro 模拟器）：/tmp/s2-blank.png（热搜/历史胶囊，真实 kw 热搜；欢迎语版 s2-blank-welcome.png）、s2-tip.png（真实 kw 联想）、s2-results.png（真实 kw 结果：序号/源徽章/歌手/时长）、s2-menu.png（7 项菜单，清理缓存/不喜欢置灰）、s2-source.png（6 源下拉+勾选）、s2-songlist.png（歌单网格真实封面+源标签）、s2-all.png（聚合结果）。
- 提交：e8ccad8、3d29df7、30e4ceb、T4 壳接入+验证（本提交）。

### 回顾
- 壳装配与 T3 init 签名天然匹配，T4 无需改壳代码；验证重心在端到端与缺陷发现。
- 真实数据验证：空态胶囊/联想/单曲结果/歌单网格/音源下拉/菜单均真实网络数据；环境网络仅 kw 稳定，kg/tx/wy/mg 搜索超时，聚合结果仅 kw 返回（多源徽章混排未能真实验证）。
- 发现缺陷（S2-T5 已全部修复，见上）：
  1. [x] `OnlineSongRow` ⋮ 用了无效 SF Symbol 名 `ellipsis.vertical`（系统目录不存在），字形不渲染；命中区与菜单功能正常。→ 改 `Text("⋮")`（16号 c-350），复验可见可点。
  2. [x] 音质徽章真实数据不显示：musicSdk 返回 `_types`，Android 在 `utils/index.ts:48` 转 `meta._qualitys`，iOS `OnlineSourceService` 直传 raw 未转换，`LxQualityBadge` 只读 `_qualitys`。→ 徽章 `from` 回退认 `_types`（实证 kw 搜索 raw 键：`_types` 对象 + `types` 数组，无 `_qualitys`），8 新单测覆盖真实结构/优先级/size=null。
  3. [x] `OnlineListView` 行长按不进多选（落穿 onTap 触发播放）。→ 根因是 onTap+onLongPress 叠加时长按松手后 tap 仍触发；改 `LongPressGesture.exclusively(before: TapGesture)` 互斥组合。XCUITest 复验：长按→选中+底栏且不播放；多选点击只切换选中；非多选点击播放。

### Backlog
- 清理缓存/不喜欢菜单项 S6/S7 补全（S2 置灰）。
- 歌单详情页 S3（搜索歌单网格点击暂推旧 SongListDetailView）。
- 联想仅 kw 源支持（对齐 Android TipList，非缺陷）。
- 歌单 all 聚合仅首页（loadMoreSongLists 对 all 不分页，对齐 Android 待复核）。
- [x] 修复上述缺陷 1/2/3（S2-T5 完成，含多选真实交互截图补验 /tmp/s2-fix-*.png）。

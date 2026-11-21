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

## 复刻 Sprint 3（歌单+排行榜，已完成）

计划：`2026-11-20-sprint3-songlist-leaderboard.md`。

- [x] T1 歌单广场重建：`SongListCategoryView/ViewModel` + `SongListTagDrawer/SongListCardGrid/OpenSongListSheet`。顶栏 38 高 SortTab（kw new/hot 下划线选中）+当前分类按钮+打开歌单 sheet（ID/链接解析 push 详情）+音源 Menu；分类抽屉宽 80% 上限 560 分组流式胶囊；网格自适应列（110+20 最少 2 上限 10）正方形封面圆角 4+2 行名字 12 号+末尾补白+分页 footer 三态+下拉刷新。
- [x] T2 歌单详情重建：`SongListDetailView/ViewModel` 头部随列表滚动（70×70 封面+播放量黑半透明白字 12 覆盖+歌单名 14+简介 13 灰 4 行，无作者）；ActionBar 三等宽「收藏歌单/播放全部/返回」（未加载完成前两个无效）；收藏整单拉全量 createPlaylist+add 记 source/sourceListId（重复收藏确认更新）；播放全部播已加载列表；歌曲列表复用 OnlineListView。搜索页歌单网格 push 同建视图（S2 遗留「暂推旧详情」随之消解）。
- [x] T3 排行榜重建：`LeaderboardView/ViewModel` + `BoardsDrawer`。顶栏音源 Menu+当前榜单名按钮；默认 kw/kw__16 热歌榜、持久化 `@leaderboard_setting`、切源自动选首榜；抽屉宽 82% 上限 200 纯文字行 14 号、选中 chevron+高亮、长按 Menu 播放/收藏（收藏记 sourceListId=board__{id}）；歌曲列表复用 OnlineListView。旧 BoardDetailView 保留不再接入。
- [x] T4 接入壳+收尾：DrawerTabShell 歌单 Tab→SongListCategoryView(service:source:playback:)、排行榜 Tab→LeaderboardView(viewModel:playback:)，与重建 init 签名天然匹配零改壳；library/theme/i18n/settings 环境由 App 根注入，卡片/打开歌单→详情 push 链路端到端接通。
- 全量 236 测试通过（S2 231 + S3 新增 5）；unsigned IPA 2.5M（DongTingYinYue-unsigned.ipa）。
- 截图（iPhone 16 Pro 模拟器，均真实 kw 网络数据）：/tmp/s3-plaza.png（广场 3 列网格+最新/最热 tab+默认/打开/小蜗音乐顶栏）、/tmp/s3-tag.png（分类抽屉：默认选中+专区/主题/心情/场景分组胶囊）、/tmp/s3-detail.png（点卡片 push 详情：70 封面+「141万」播放量条+收藏歌单/播放全部/返回 ActionBar+歌曲列表）、/tmp/s3-board2.png（排行榜顶栏小蜗音乐+热歌榜+真实歌曲列表）、/tmp/s3-board-drawer2.png（榜单抽屉：热歌榜 chevron 选中高亮+20 余榜单纯文字行）。
- 提交：49a7e49、45787ce、7578c30、T4 壳验证+收尾（本提交）。

### 回顾
- 重建保持 init 签名兼容（service/source/playback、viewModel/playback），壳与环境装配零改动即接通，验证重心在端到端真实数据。
- 模拟器 UI 驱动经验：`simctl spawn defaults write` 写 root 域不进 app 沙盒容器；改 app 容器 plist 需先 kill sim cfprefsd（宿主进程可直接 kill）清缓存；System Events `click at` 坐标语义不可靠且误触菜单，改用 CGEvent 绝对坐标点击（窗口=titlebar 52pt+设备 874pt 映射）。
- 收藏整单/播放全部行为对齐 Android listAction；temp-list 后台全量与 listUpdateInfo 自动跟踪留 Backlog。

### Backlog
- hotTag「热门」组：musicSdk songListTags 返回 {tags, hotTag}，但 `OnlineSourceService.songListTags` 仅暴露 tags，抽屉缺热门组（SongListTagDrawer/ViewModel 已留注）。
- temp-list 播放优化 S5：播放全部/榜单播放当前直接播已加载列表，Android setTempList+后台拉全量替换（对照 listAction.ts handlePlay）。
- listUpdateInfo 自动更新跟踪：Android syncSourceList 源歌单变更自动跟踪待补（重复收藏确认更新已实现）。
- 打开歌单链接解析完善：OpenSongListSheet 现支持 ID/部分链接格式，Android 多源链接正则全集待对齐。

## 复刻 Sprint 4（我的列表+.lxmc，已完成）

计划：`2026-11-20-sprint4-mylist.md`。

- [x] T1 .lxmc gzip 编解码器：`LxmcCodec`（RFC1952 gzip 信封 playListPart_v2/playList_v2，与桌面版导入导出互通），TDD。
- [x] T2 列表排序/去重纯逻辑：`ListOrganize.sort`（歌曲名拼音 localizedStandardCompare 升/降/随机、艺术家/专辑/时长/来源）+ `duplicateGroups`（归一化歌名分组），TDD。
- [x] T3 我的列表 UI 重建：`MineView` + 列表抽屉（default/love/用户列表/temp 顺序+当前高亮）+ 管理菜单（新建/重命名/排序/重复歌曲/导入/导出/导出全部/移除）+ 列表内搜索；排序 sheet 字段/方向单选、去重确认 alert。
- [x] T4 歌曲菜单动作+换源：我的列表 9 项菜单（播放/稍后/添加到/移动到/调整位置/换源/复制歌名/音源详情/移除）、`ToggleSourceMatcher`+`replaceSong` 纯逻辑 TDD、换源 sheet（源 tab+候选列表+试听）、位置调整 sheet、多选批量动作。
- [x] T5 接入壳+端到端+收尾：DrawerTabShell 我的列表 Tab→`MineView(container:playback:)` 与 T3 init 天然匹配零改壳；ListManageMenu 内嵌导入逻辑抽为 `LxmcImporter`（.part 同 id 冲突→覆盖/复制 id+"__"+ts、.all love↔loved 映射、default/love 覆盖保留本地名），10 新单测含 Store→encodeAll→decode→新 Store round-trip 与 loved→love→loved 往返；修复 `OnlineListView` ForEach 重复 id 缺陷（我的列表允许重复歌曲，改 `id:\.offset`）。
- 全量 285 测试通过（S3 236 + S4 新增 49，含 T5 LxmcImporter 10）；unsigned IPA 2.8M（2,906,948 字节，LxMusic-unsigned.ipa，sha256 8a5539a8409ca5d1c99e92d2ba3db473714062f9240a0e0ad740875a436ddd34）。
- 截图（iPhone 16 Pro 模拟器，沙盒注入 library.json 测试数据+真实 kw 换源候选，逐张 Read 验证）：/tmp/s4-a-mylist.png（我的列表页：试听列表 5 首含重复对）、s4-b-drawer.png（列表抽屉 default/love/用户/temp 顺序+选中高亮）、s4-c-manage.png（管理菜单 8 项）、s4-d1-sort.png+s4-d1-sort-selected.png（排序 sheet 字段/方向单选）、s4-d2-sorted.png（拼音升序结果）、s4-e-dedupe.png（去重确认 alert）、s4-f-songmenu.png（我的列表歌曲菜单 9 项）、s4-g-toggle-source.png（换源 sheet 源 tab+真实候选）、s4-h-multiselect.png+s4-h2-selectall.png（长按多选底栏 单选/区间/全选/取消+选中高亮、全选→反选）。
- 提交：c51995d、7d93692、aa5fc16、53f085e、T5 壳验证+收尾（本提交）。

### 回顾
- 壳装配零改动：MineView init 与 DrawerTabShell 既有装配签名一致；验证重心在 .lxmc 往返与端到端交互。
- round-trip 单测锁定桌面兼容性：Store 数据→encodeAll→decode→导入新 Store 后 playlists/songs 全等；love↔loved 双向映射无损。
- E2E 经验：注入沙盒 library.json 时 Swift 合成 Codable 要求全部非可选键（缺 isLoved 致整份解码失败→空列表）；CGEvent 绝对坐标点击+PIL 像素簇定位行/按钮中心，瞬态吞点击需重试；长按多选需 hold≥0.4s（LongPressGesture 阈值）。
- 发现缺陷（已最小修复）：ForEach 以歌曲 id 作 ForEach id，我的列表重复歌曲（去重前同 id 共存）导致行丢失→改 `id:\.offset`，截图复验重复行可见。
- 遗留文件裁定：壳/抽屉无「最近播放」入口，旧 `RecentSongsView/UserPlaylistDetailView/HomeView` 保留不删，记 Backlog 待后续 sprint 补入口。

### Backlog
- findMusic 完整 9 级回退+versionChars 版本号匹配+专辑匹配（换源现简化匹配，对照 Android findMusic.ts）。
- 关联本地文件夹：Android SAF 目录授权扫描，iOS 无对应机制待设计（安全范围书签/文件 App 导入）。
- 列表同步 syncSourceList / listUpdateInfo 自动更新跟踪（重复收藏确认更新已实现）。
- 不喜欢规则（S7）。
- 编辑元数据 local（本地歌曲标签编辑）。
- 清理缓存（S6）。
- 批量动作 i18n 缺键补齐（批量稍后播放/批量添加到等文案键）。
- temp 列表排序/去重（现仅用户列表开放管理菜单排序/去重）。
- 试听取消恢复从头播放（换源试听取消后原曲恢复播放行为对齐 Android）。
- 最近播放入口：保留 RecentSongsView/UserPlaylistDetailView/HomeView 遗留文件，后续 sprint 补抽屉/壳入口与导航。

## 复刻 Sprint 5（播放详情+播放核心，已完成）

计划：`2026-11-21-sprint5-playdetail.md`。

- [x] T1 5 播放模式+切歌策略：`PlayMode`（listLoop/random/list/singleLoop/none 循环序）+`PlayNextPolicy`（自动 ended：list 末停/singleLoop 重播/none 停/random 过滤 playedList；手动 list/singleLoop/none 视作 listLoop；prev 优先 playedList 历史）TDD 14+7 用例；playMode 持久化 player.togglePlayMethod。
- [x] T2 音质降级链+倍速/音量：`QualityResolver`（flac24bit→flac→320k→128k 从所选档 slice，歌曲+源支持交集）TDD 7 用例；ScriptSourceManager 键迁 player.playQuality（旧 playback.quality 迁移一次，auto→flac24bit 起）；PlayerEngine rate/volume（play 用 player.rate 防重置）；控制器 playbackRate 0.6-2.0/volume 0-1 钳制+持久化。
- [x] T3 错误切歌/定时退出/进度保存：URL 失败重试一次仍败→错误 5s 后自动 next（autoNextDelay 可注入）；SleepTimer onFire 裁定 timeoutExitPlayed（播完当前曲退出 stopAfterCurrent）否则立即 pause；player.isSavePlayTime 2s 节流存档 playback.savedPlayInfo（songs/index/time）init 恢复 paused+加载后 seek。TDD 11 用例。
- [x] T4 PlayDetail 重建：Header（返回/歌名歌手/定时/设置）+TabView 双页滑动（封面/歌词，歌词页 keepAwake）+PlayInfo 进度拖动+3 大控制钮+MoreBtn4（桌面歌词置灰/收藏到/模式循环/评论置灰）；PlayerSettingPopup 五项（歌词进度开关/音量/倍速含重置/字号 100-300/对齐三选）；TimeoutExitSheet 自由分钟输入+播完再退开关+剩余/取消（替换旧 SleepTimerSheet 预设 UI）。
- [x] T5 歌词页+PlayerBar+收尾：LyricView 重建（字号 lrcFontSize/10、对齐、激活 c-primary 高亮、0.42 自动滚动、手动拖动暂停 3s、翻译行 0.8 倍、点击行 seek、歌词进度条开关、空歌词态）；`LyricIndex.activeIndex` 纯逻辑 TDD；PlayerBar 顶部细进度线+allowProgressBarSeek 核对；i18n 三语补键。
- 全量 337 测试通过（S4 285 + S5 新增 52）；unsigned IPA 2.9M（2,948,477 字节，LxMusic-unsigned.ipa，sha256 b5d6d737e3b9c178427c81dda24e373b82138a03d1e74b9bb2087776a9980efc）。
- 截图（iPhone 16 Pro 模拟器，真实 kw 播放晴天，逐张 Read 验证）：/tmp/s5-a-cover.png（封面页 Header+进度+控制+MoreBtn）、s5-b-lyric.png（歌词页激活高亮+居左+控制条）、s5-c-setting.png（设置弹窗五项：歌词进度开关/音量 100/倍速 1.50+重置/字号 210/对齐居左中右）、s5-d-rate.png+s5-d2-rate-progress.png（倍速 1.5x 生效）、s5-e-timeout.png+s5-e2-timeout-active.png+s5-e3-timeout-cancel.png（定时输入/生效剩余/取消）、s5-f1-f5-mode.png（模式循环 5 态图标）、s5-g-bar.png（PlayerBar 细进度线）、s5-h-lyricfont.png（字号调大对比）、s5-p1-manualscroll.png+s5-p2-resume.png（手动拖动暂停/3s 恢复自动滚动）。
- 提交：fb9c992（+d271135 pbxproj）、3149779、8bf90a0、71fa760、T5 收尾（本提交）。

### 回顾
- 切歌语义纯函数化（PlayNextPolicy 注入 randomPick）使 5 模式×手动/自动×playedList 组合可单测锁定，避免引擎耦合。
- AVPlayer.play() 会重置 rate=1：倍速必须 play 后重设 player.rate，已用 rate 属性统一。
- 音质语义纠正：旧 selectQuality 取「最高可用」与 Android「从所选档向下」不同，迁移旧键保证用户选择不丢。
- T5 子代理达轮次上限（截图验证耗时长），收尾（测试/IPA/backlog/commit）由主代理接续完成——长验证任务拆分派发更稳。

### Backlog
- 横屏 Horizontal 布局（Android screens/PlayDetail/Horizontal）。
- 桌面歌词（iOS 无对应机制，置灰）。
- 评论入口 Comment 页（S7）。
- 罗马音歌词建模（Lyric 模型现仅 translation；rlrc 解析待补）。
- tempPlayList 独立插队队列（现 playNext(_:) 插入 queue 近似 Android tempPlayList）。
- 后台错误直接 next、URL 刷新 2 次完整重试、25s/100s 加载超时兜底（现前台重试一次+5s next）。
- isAutoCleanPlayedList 自动清理 playedList。
- startupAutoPlay / startupPushPlayDetailScreen 启动行为键。
- 蓝牙歌词/通知封面等 Android 特有键（isShowBluetoothLyric/isShowNotificationImage）。
- 缓冲状态字（引擎未暴露 buffering 态，PlayInfo 状态字现仅加载中/错误）。
- 音质单选 UI（设置页 Player 分组，S6）。

## 复刻 Sprint 6（设置全量复刻+user-api，已完成）

计划：`2026-11-21-sprint6-settings-userapi.md`。

- [x] T1 运行时 buffer/zlib/randomBytes：`ZlibBridge`（zlib 信封 0x78 0x9C + Compression COMPRESSION_ZLIB raw deflate + adler32 BE；inflate 校验 CMF&0x0F==8 且 (CMF<<8|FLG)%31==0），SourceRuntime utils 桥接 + bytesToBase64 二进制安全，TDD（node 对照 fixture `eJzLSM3JyQcABiwCFQ==`）。
- [x] T2 pic action provider：`picURL(for:)` async 非 throwing + `validatedPicURL` ≤2048 /^https?:/，封面加载失败回退，TDD。
- [x] T3 设置壳+Basic+Player：横向 10 分组 Tab nav（高 50）+单滚动页 scrollTo 锚点；LxSection 5px 竖条/LxCheckRow/LxRadioGroup need/LxInputRow onBlur/LxSliderRow；Basic 9 开关+主题网格（29px 色块/36px 框）+语言+fontSize 预览+apiSource 单选+「自定义源管理」入口；Player 10 开关+cacheSize 1GB 钳制+音质 4 单选（label 用原始 id，对照 Android PlayHighQuality）。
- [x] T4 其余八分组：桌面歌词置灰、备份 .lxmc 导入/导出（冲突覆盖/新建副本）、其他缓存清理确认、版本检查更新、关于链接、同步暂留 legacy 远程备份段（S7 清理）。
- [x] T5 user-api 单选激活+在线导入+管理：common.apiSource 单活（""/default/bundled-default→bundled-default），无多源 fallback，scriptError 暴露；ScriptStore importOnline /^https?:\/\//+9MB、上限 20、id user_api_rand3_ts、元数据截断 name24/desc36/author56/homepage1024/version36；删除当前源回退 default；setAllowShowUpdateAlert。
- [x] T6 收尾修复+验证：sheet 内 NavigationView+toolbar 在 iOS18 模拟器点击失效→SourceManagerView 纯 SwiftUI 头部（关闭/标题/+Menu 本地导入/在线导入），sheet 挂 SettingsView 外层；横向 Tab 与内容同处一个 ScrollViewReader 时 scrollTo 静默失效→reader 仅包内容、onChange(activeGroup) 跳转；scrollDismissesKeyboard(.immediately) 近似 Android onBlur 回写；i18n 缺键补齐（list_import_part_button_copy/setting_version_show_ver_modal/version_title_latest/setting_basic_source_default/setting_basic_source_user_api_btn）。
- 全量 366 测试通过（S5 337 + S6 新增 29）；unsigned IPA 3.0M（3,132,656 字节，LxMusic-unsigned.ipa，sha256 a25a23eb5bc53b0a9373b81e092ba7ca6f7f954e824f0fa92cfa2d5a1cc64596）。
- 截图（iPhone 16 Pro 模拟器，逐张 Read 验证）：/tmp/s6-a-basic.png+s6-a2-basic-en.png（Basic 中/英）、s6-b1-themegrid.png+s6-b2-blue.png+s6-b3-green.png（主题网格/切换）、s6-c1-font130.png+s6-c2-en.png（字号预览/语言）、s6-d1-player.png+s6-d2-cache-quality.png（Player 分组/缓存+音质单选）、s6-e3-clamp.png+s6-e6-blurcommit.png（输入钳制/失焦提交）、s6-f1-lyricdesktop-zh.png+s6-f2-search-zh.png（其余分组）、s6-g1-backup-zh.png+s6-g2-sharesheet.png（备份导出分享）、s6-h1-clearconfirm.png（缓存清理确认）、s6-j1-version-zh.png+s6-j2-updatealert.png（版本分组）、s6-i1-manager.png（管理页纯头部）、s6-i3-menu.png（+菜单）、s6-i6-online-input.png+s6-i7-url-typed.png+s6-i8-imported.png（在线导入输入/URL/成功+新行）、s6-i2-select.png（行单选使用中）、s6-i5-toggle.png（更新弹窗开关）、s6-i4-delete.png（删除确认）、s6-i9-fallback.png（删激活源回退内置）、s6-t5-green.png（主题恢复绿意盎然）、s6-t8-tabscroll.png（Tab 锚点滚动）。
- 提交：0b7982a、e4314fd、7aa0df3、24e3767、caa52bc、T6 收尾（本提交）。

### 回顾
- iOS18 模拟器 sheet 内 NavigationView+toolbar 整列点击失效：统一 PlayerQueueSheet 纯 SwiftUI 头部模式；sheet 挂外层容器避免 ScrollView 内容中 present。
- 横向 Tab ScrollView 与内容 ScrollView 同处一个 ScrollViewReader 时 scrollTo 静默失效：reader 仅包内容，Tab 改 activeGroup 经 onChange 触发跳转（复验双向滚动）。
- 子代理截图密集型任务再达轮次上限（T5/T6），主代理接续收尾；在线导入复用遗留 python http.server fixture（127.0.0.1:8791/test.js），JXA CGEvent 点击 + System Events keystroke 输入 URL 完成端到端。
- 输入提交语义：Android InputItem 点击外部 onBlur 回写；iOS 以滚动收起键盘触发失焦提交近似。

### Backlog
- 评论页 Comment（S7）：hot/new 双 tab limit 15 分页+楼层回复+五源 comment API（musicSdk/<src>/comment.js），入口仅 PlayDetail MoreBtn。
- lx sync 客户端（S7）：hello/id/ah 握手（md5+AES-128-ECB+RSA-2048 OAEP）、WS message2call RPC、>1024 gzip cg_ 前缀、ping 31s、backoff 重连、list/dislike 双模块 merge/overwrite 模式弹窗；替换 legacy 远程备份同步段。
- 不喜欢规则（S7）：name@singer 换行规则串 @dislike_list、player 切歌过滤+歌曲菜单不喜欢+当前曲被 dislike 时 playNext(true)、设置 Other 规则编辑弹窗。
- PactModal（S7）：common.isAgreePact 首启 20s 倒计时接受/不接受退出，接受后免费开源提示；VersionModal 更新窗口（version.json 8 源回退、忽略版本）替换现检查更新 alert。
- 清理自建遗留（S7）：同步遗留三件套（设置段/服务/远程备份客户端）+SyncSettingsGroup 遗留同步段、HomeView/HomeViewModel/UserPlaylistDetailView/RecentSongsView、AccountBindingView（AccountStore 连带评估）、MiniPlayerView/LyricDetailView/LxSongBadge；CommentSheet/OnlineComment 由 Comment 页评估复用。
- 桌面歌词机制、fontSize 全局应用、allowShowUpdateAlert 更新通道实测、Log 系统、横屏设置语义、useSystemFileSelector/alwaysKeepStatusbarHeight 语义。
- toast 设施（现 alert 近似）。

## 复刻 Sprint 7（评论+同步+不喜欢+Pact/Version，已完成）

计划：`2026-11-21-sprint7-comment-sync-dislike.md`。

- [x] T1 不喜欢规则：DislikeRules（行 split \n、@ split maxSplits 1、@→# lowercase trim、names/musicNames/singerNames 三集合精确匹配、canonical 去重保序）+ DislikeSkip 播放切歌过滤 + DislikeStore（@dislike_list）+ 歌曲菜单不喜欢/当前曲被 dislike 时 playNext(true) + Other 设置 DislikeEditSheet 规则编辑弹窗，TDD。
- [x] T2 评论数据层：comment API limit 15（OnlineSourceService）+ OnlineComment 模型锁定 CommentModelTests（total/maxPage/replies/images 字段锁）。
- [x] T3 评论页 UI：CommentView sheet（播放页 bubble.right 入口）、hot/new TabView pager、CommentPageModel 状态机（loading/refreshing/end/error/idle、page 从 1、失败重试≤2、按 id 去重、下拉刷新重置）、楼层（avatar 36 圆角 4、正文 3 行折叠、回复缩进 20+虚线、图片开关）、CommentProviding 注入；9 单测（时点 393 绿）。UI 未能模拟器 E2E（全音源 musicUrl 不可达），真机清单见 Backlog。
- [x] T4 同步加密+协议：SyncCrypto（AES-128-ECB PKCS7、key=base64(md5hex(authCode).prefix(16) ASCII)、RSA-2048 OAEP-SHA1）+ SyncProtocol（helloMsg/idPrefix/authMsg/msgConnect、message2call、>1024 gzip cg_ 前缀），node 对照 fixture 验证；md5 互通键序以有序序列化锁定。
- [x] T5 SyncClient：/hello /id /ah 握手（codeAuth/keyAuth、KeyInfo 按 serverId 持久化 sync.authKeys）、WS socket?i&t、message2call RPC、ping 31s、backoff 重连、list/dislike 双模块 merge/overwrite；Tools/sync-mock/server.mjs + SyncClientTests 集成。
- [x] T6 同步设置 UI：SyncSettingsGroup status 绑 syncClient.status、enable→start/stop、missingAuthCode→ConfirmAlert 输 authCode；SyncModeModal（serverName+模块、sync__list_mode_*/sync__dislike_mode_* 双向 merge/overwrite）；删遗留同步三件套（设置段/服务/远程备份客户端）+ AppContainer.sync。
- [x] T7 PactModal+VersionModal：Pact 首启 20s 倒计时接受/不接受退出、接受后免费开源提示（硬编码中文逐字）；VersionChecker 8 URL 回退（timeout 10s 重试≤3）、VersionModal checking/idle/error + isLatest/new/unknown + ignore_version；VersionSettingsGroup 按钮开更新窗口（删假「已是最新版本」alert）、About pact 入口启用；iOS update 按钮降级 openUrl Releases 页。
- [x] T8 清理+收尾：删 14 死文件（HomeView/HomeViewModel/UserPlaylistDetailView/RecentSongsView/AccountBindingView/MiniPlayerView/LyricDetailView/CommentSheet/BoardDetailView/SongContextMenu/SongDetailView/AccountStore/PlatformAccountService/AccountStoreTests）；LxSongBadge.swift 实含活 LxQualityBadge 枚举→更名 LxQualityBadge.swift 保留；BoardDetailViewModel 保留（LeaderboardViewModelTests 仍覆盖分页）；移除 AppContainer.account/LxMusicApp environmentObject/RootView \.lyricService 注入；xcodegen+全量回归+IPA。
- 全量 447 测试通过（1 环境守卫 skip；S6 366 + S7 新增 84 − 清理删 AccountStoreTests 3）；unsigned IPA 2.9M（2,956,999 字节，build/release/LxMusic-unsigned.ipa，sha256 88ccf4143a5fb1241ae0691f2597e385f297bbfb69e856091791d5f78bf3c626）。
- 截图（iPhone 16 Pro 模拟器，逐张 Read 验证）：s7-state0–13/s7-menu/s7-menu2（不喜欢规则编辑+歌曲菜单）、s7-e2e-0–33（sync mock 握手/list/dislike 同步 E2E）、s7-t6-ui0–8/s7-s1-connected/s7-s2-settings（Sync 组无遗留段+模式弹窗）、s7-p1-pact/s7-p2-accept/s7-p3-freealert（首启协议倒计时/接受/免费提示）、s7-v1-modal/s7-v1-settings-group（更新窗口）、s7-f1-home/s7-f2-mylist（T8 壳/搜索/我的列表回归）；s7-f3-playdetail 跳过（本环境全音源 musicUrl 不可达，NowPlaying 需已解析播放 URL）。
- 提交：df409e5、7e2de46、c3e4931、1de4cec、e6b4935、2e3700f、720472d、519208a、T8 收尾（本提交）。

### 回顾
- 本环境所有音源 musicUrl 不可达（wy/kg 超时、kw/mg 挂起）→评论页/播放详情无法模拟器 E2E，数据层/状态机以单测覆盖，真机手动清单沉淀 Backlog。
- 本机 nginx 占用 9527→sync mock 与集成测试经 PORT/SYNC_E2E_PORT env 换空闲端口（720472d），不动 nginx。
- 死代码清理须按「文件内定义的类型」grep 而非文件名：LxSongBadge.swift 实存活 LxQualityBadge（OnlineSongRow/MusicToggleSourceSheet/测试消费）→更名保留；SongDetailView 私有 \.lyricService 环境键由 RootView 注入→随删注入行。
- 评论入口对齐 Android player-only：BoardDetailView 删后 SongContextMenu→SongDetailView 链零引用→连删；BoardDetailViewModel 因测试保留。
- 播放错误提示为 RootView 模态 alert 且 autoNext 重试清空 errorMessage 致 alert 闪烁（Android 为 toast），见 Backlog。

### Backlog
- 桌面歌词机制。
- fontSize 全局应用。
- 横屏布局/横屏设置语义。
- 罗马音歌词。
- tempPlayList（试听列表语义对齐）。
- 蓝牙/通知栏媒体按键。
- 缓冲文案（buffering 提示字）。
- version 更新按钮 iOS 降级为打开 Releases 页（无 APK 安装通道）。
- md5 互通键序（已用有序序列化锁定，防回归）。
- Log 系统。
- toast 设施（现 alert 近似）。
- 评论页 UI 未能模拟器 E2E（本环境所有音源 musicUrl 不可达：wy/kg 超时、kw/mg 挂起；需真机手动验证：播放页 bubble.right→热评/最新 pager→楼层展开/回复→图片开关→下拉刷新→到底加载）。
- 播放错误提示为 RootView 模态 alert 且 autoNext 重试清空 errorMessage 导致 alert 闪烁（Android 为 toast，待改）。
- 本机 nginx 占用 9527（sync mock 用 PORT env 换端口）。
- OnlineListView 行无 loading 指示已核实与 Android ListItem 一致（非缺陷）。

## 复刻 Sprint 8（竖屏保真打磨，已完成）

计划：`2026-11-21-sprint8-vertical-fidelity.md`。

- [x] T1 抽屉保真：品牌头 `BrandMark` + 底部固定「音乐管理/设置/退出应用」，退出改为 iOS 兼容的 suspend（commit c16a9a1）。
- [x] T2 首页横滑：`common.homePagination` 开关（默认开），`PagerScrollConfigurator` 关闭底层 bounce，5 Tab 整页横滑（commit 991e5e3）。
- [x] T3 播放条三处修正：`MusicNameFormatter.title` 单行标题模板、长按播放条按 `currentListID` 跳「我的列表」、`common.autoHidePlayBar` 键盘弹起时隐藏（commit f8ecce7）。
- [x] T4 歌单分类热门组：`OnlineSourceService.songListTags` 暴露 `hotTag`，`OnlineSongListTagInfo` 纯逻辑 + 抽屉「热门」分组渲染（commit 86aa6df）。
- [x] T5 主题运行时决策：`ThemeDecision`（auto/dark/light + `hideBgDark`），Basic 组四个主题开关接入（commit 49d1d6f）。
- [x] T6 Shell 主题效果：`LxScreenBackground` 动态背景 + `LxFontShadow` 字体阴影应用至抽屉壳/页面（commit 8193a20）。
- 全量 471 测试（1 环境守卫 skip）、0 failures；Debug 模拟器构建/安装/启动验证通过。
- unsigned Release IPA：`LxMusic-unsigned.ipa`，3,017,138 字节，sha256 `a19e8a38a73626036a08198fb66df6ecfd619e7aeb6086608456b562ae8c0fb4`。
- 截图（iPhone 16 Pro 模拟器，均 `simctl io booted screenshot` 并 Read）：`/tmp/s8-f1-drawer.png`（抽屉品牌头/底部按钮）、`/tmp/s8-f2-hot.png`（歌单分类抽屉热门组）、`/tmp/s8-f3-theme.png`（设置 Basic 主题开关）、`/tmp/s8-f4-bar.png`（播放条单行标题）、`/tmp/s8-f5-jump.png`（长按播放条跳回我的列表）。当前会话无图像目视输入，截图文本由 OCR 辅助确认；播放条/长按截图用沙盒注入的本地 WAV 音频完成端到端验证。

### 回顾
- 纯逻辑先行：`MusicNameFormatter`/`ThemeDecision`/`OnlineSongListTagInfo` 用 TDD 锁定格式、主题回退和 hotTag 分组语义，UI 装配后全量回归。
- 壳层改动集中在 `DrawerTabShell`/`LxPlayerBar`/主题背景，保持各 Tab ViewModel 与初始化签名不变，无需改业务测试。
- 本环境在线音源 musicUrl 仍不可达；S8 截图用模拟器本地音频 fixture 驱动真实 `PlayerEngine.current` 与 `currentListID`，避免把网络问题误判为 UI 缺陷。
- 截图密集型验证使用临时 XCUITest target 驱动坐标点击/长按，完成后移除，不进入提交。

### Backlog
- 横屏布局与横屏设置语义（Android Vertical/Horizontal 双布局）。
- tempPlayList 独立插队队列（现 `playNext(_:)` 插入 `queue` 近似）。
- 罗马音歌词建模（Lyric 现仅 translation，rlrc 解析待补）。
- fontSize 全局应用（现主要作用播放页歌词/设置预览）。
- 本地歌曲元数据编辑与关联本地文件夹（iOS 安全范围书签/文件 App 导入待设计）。
- 打开歌单深链解析完善（现支持 ID/部分链接格式，Android 多源正则全集待对齐）。
- 桌面歌词机制、蓝牙/通知栏媒体按键、缓冲状态字、Log 系统、toast 设施。
- 评论页/播放详情真机验证（本环境全音源 musicUrl 不可达）。

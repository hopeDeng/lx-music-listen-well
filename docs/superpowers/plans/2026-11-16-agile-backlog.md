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

# Sprint 6 设置全量 + user-api Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 复刻 Android 设置页（横向 10 分组 Tab+单页滚动、内联 CheckBox 单选、主题网格、字号预览）与 user-api 管理语义（单选启用/在线导入/元数据/上限20），补齐脚本运行时 utils.buffer/zlib/randomBytes 与 pic action。

**Architecture:** preload JS 补纯 JS utils（buffer/randomBytes）+ SourceRuntime 增 zlib 原生桥（Compression+zlib 信封）；ScriptSourceManager 增 picURL provider；SettingsView 重建为 10 分组；ScriptStore/ScriptSourceManager 改 common.apiSource 单选激活。

**Tech Stack:** SwiftUI iOS16、XCTest、JavaScriptCore、Compression、LxSettings、LxThemeManager、LxI18n、LxmcCodec/LxmcImporter。

**权威参考（Android，相对 lx-music-mobile/src/）：**
- 结构：`screens/Home/Views/Setting/Vertical/NavList.tsx:57-63`（横向 ScrollView 高50，选中 c-primary-background-active 背景）+`Vertical/Main.tsx:52-66`（单页 FlatList 渲染全部组）；横屏分组序 `Horizontal/Main.tsx:14-25`：['basic','player','lyric_desktop','search','list','sync','backup','other','version','about']（**无独立 lyric 组**，翻译/罗马音开关在 player）。
- 通用件：`components/Section.tsx`（左 5px 主题色竖线标题）、`CheckBoxItem.tsx`（paddingLeft 25）、`InputItem.tsx`（onBlur 回调 onChanged(text,callback) 回写规范化值）、`components/common/CheckBox/index.tsx:38-48`（**单选=内联 CheckBox 组 need=true，已选中 disabled 不可取消**，非弹窗）。
- Basic（`settings/Basic/index.tsx`）：开关 player.startupAutoPlay/player.startupPushPlayDetailScreen/common.showBackBtn/common.showExitBtn/common.autoHidePlayBar/common.homePageScroll/common.allowProgressBarSeek/common.useSystemFileSelector/common.alwaysKeepStatusbarHeight；Theme 网格（`Theme/Theme.tsx`：16 主题色块 29px 圆角4 外框36 选中描边 c-theme，默认仅选中+「显示更多」）；common.drawerLayoutPosition(left/right)；common.langId；FontSize（0.8/0.9/1/1.1/1.2/1.3 单选+实时预览, FontSize.tsx:14-45）；common.shareType(system/clipboard)；common.apiSource（内置+用户脚本单选）；common.sourceNameType(real/alias)。
- Player：开关 player.isSavePlayTime/isAutoCleanPlayedList/isHandleAudioFocus/isEnableAudioOffload/isShowBluetoothLyric/isShowBluetoothFullLyric/isShowNotificationImage/isShowLyricTranslation/isShowLyricRoma/isS2t；player.cacheSize 数字输入（MaxCache.tsx:10-33 parseInt NaN/负→'' 上限1GB number-pad）；player.playQuality 单选（PlayHighQuality.tsx:29 [flac24bit,flac,320k,128k]）。
- List：开关 list.isClickPlayList/isShowAlbumName/isShowInterval（键名核对 defaultSetting）；list.addMusicLocationType(top/bottom)。
- LyricDesktop：desktopLyric.enable/isLockLyric/isShowToggleAnima/isSingleLine 开关+颜色预设+滑块 textSize 100-500 step2/viewWidth 10-100/maxLineNum 1-8/textOpacity 10-100 step2+textPositionX/Y 单选。**iOS 无桌面歌词机制→整组显示但控件置灰+组内说明（Backlog）**。
- Search：开关 search.isShowHotSearch/isShowHistorySearch（键名核对）。
- Sync：sync.enable 开关（host 空禁用）+host 输入校验 /^https?:\/\/\S+/i+authCode+历史 Popup（iOS 已有 SyncSettingsSection 核对补齐）。
- Backup：`Backup/Part.tsx:19-24` 仅列表导入/导出按钮（.lxmc，复用 LxmcImporter/encodeAll+分享）。
- Other：ResourceCache（缓存大小显示+confirm 清除, ResourceCache.tsx:24-49）、MetaCache（otherSource/lyric 计数+分别清除）、DislikeList（S7 置灰）、Log。
- Version/About：Version.tsx 最新/当前版本+检查更新按钮（iOS 无更新通道→显示当前版本+「已是最新」裁定记 Backlog）；About.tsx:24-40 GitHub readme/releases/issues/FAQ 链接+Pact 许可弹窗（S7 做弹窗，本 Sprint 链接齐）。
- user-api 管理：`Basic/UserApiEditModal/List.tsx:20-64`（行 name+v版本+author+description+allowShowUpdateAlert 开关+×删除 confirm；删除当前源回退内置 :83-96）；**启用=单选 common.apiSource，多脚本并存上限20**（ImportBtn.tsx:36）；导入 local(.js 文件)/online（URL /^https?:\/\// 拉取 >9MB 拒绝, ScriptImportOnline.tsx:88-107）；元数据 `utils/data.ts:526-573`（开头 /*...*/ 块逐行 @key value，截断 name24/description36/author56/homepage1024/version36；id=user_api_${random3}_${ts}）。
- preload：`android/app/src/main/assets/script/user-api-preload.js`（utils.buffer.from/bufToString :385-425 纯 JS；randomBytes :352-384 Math.random；**zlib 被注释 :426-443**——iOS 补原生桥超集兼容桌面脚本）；native 六函数 str2b64/b642buf/str2md5(encodeURIComponent 后)/aes_encrypt/rsa_encrypt/set_timeout（iOS SourceRuntime 已有前五+timeout 核对）；pic 校验 string ≤2048 /^https?:/（preload:217-260）；三 action musicUrl/lyric/pic（local 三 action 其余仅 musicUrl, supportActions :161-168）。

**iOS 现有：**
- `LxMusic/Resources/user-api-preload.js`：与 Android 同构（buffer/zlib/randomBytes 注释态 :136-141）；`LxMusic/Core/SourceEngine/SourceRuntime.swift`（353行）：native 桥 str2b64/b642buf/str2md5/aes/rsa 已注入（:181-197），AESCipher/CryptoPrimitives 已有。
- `LxMusic/Resources/music-sdk.js`：内置 bundle 已含 pako inflate+aesDecrypt（kw/kg/tx 歌词/wy 加密自足，173 处 zlib 引用）——**内置源不需补**。
- `ScriptSourceManager.swift`：musicURL/lyric 走启用脚本顺序回退（需改单选激活）；**无 pic**。
- `ScriptStore.swift`：scripts/setEnabled/enabledScripts/importScript(from:)（需增 online 导入/删除/上限/元数据截断核对）。
- `Features/Settings/`：SettingsView.swift（249行旧自创版，重建）、SourceManagerView.swift（249行，升级）、AboutView.swift、SyncSettingsSection.swift、DocumentPickerPresenter.swift。
- LxSettings 全量键已含 common.*/list.*/search.*/desktopLyric.*/sync.*（S1 移植核对）。
- 测试模式参考 `LxMusicTests/MusicSDKRuntimeTests.swift`（JSContext 跑 bundle）。

**构建/测试：** cd 仓库 && xcodegen generate && xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build|test，timeout 600000。每 Task 提交。

---

### Task 1: 脚本运行时 utils 补齐（TDD）

**Files:**
- Modify: `LxMusic/Resources/user-api-preload.js`（ uncomment/实现 utils.buffer.from/bufToString、utils.crypto.randomBytes、utils.zlib.inflate/deflate 调原生桥）
- Modify: `LxMusic/Core/SourceEngine/SourceRuntime.swift`（注入 __lx_native_call__utils_zlib_inflate/deflate，base64 入出）
- Create: `LxMusic/Core/SourceEngine/ZlibBridge.swift`（zlib 信封：deflate=0x78 0x9C+raw deflate+adler32 BE；inflate 跳 2 字节头校验 CMF/FLG+raw inflate+可选 adler 校验；Compression COMPRESSION_ZLIB）
- Test: `LxMusicTests/SourceRuntimeUtilsTests.swift`

- [ ] **Step 1: 写失败测试**（JSContext 加载 preload+注入原生桥，对照 MusicSDKRuntimeTests 装配方式；若 preload 装配入口在 SourceRuntime 内部则抽可测静态方法 makeContext()）：

```swift
import XCTest
import JavaScriptCore
@testable import LxMusic

final class SourceRuntimeUtilsTests: XCTestCase {
  private func evalUtils(_ js: String) -> String? {
    let context = SourceRuntime.makeUtilsTestContext()
    context.evaluateScript(js)
    return context.objectForKeyedSubscript("result")?.toString()
  }
  func testBufferBase64RoundTrip() {
    XCTAssertEqual(evalUtils("var result = utils.buffer.bufToString(utils.buffer.from('hello 洛雪', 'utf8'), 'base64')"), Data("hello 洛雪".utf8).base64EncodedString())
  }
  func testBufferFromBase64() {
    XCTAssertEqual(evalUtils("var result = utils.buffer.bufToString(utils.buffer.from('aGVsbG8=', 'base64'), 'utf8')"), "hello")
  }
  func testBufferHex() {
    XCTAssertEqual(evalUtils("var result = utils.buffer.bufToString(utils.buffer.from([0x68,0x69]), 'hex')"), "6869")
  }
  func testRandomBytesLength() {
    XCTAssertEqual(evalUtils("var result = String(utils.crypto.randomBytes(16).length)"), "16")
  }
  func testZlibRoundTrip() {
    XCTAssertEqual(evalUtils("var result = utils.buffer.bufToString(utils.zlib.inflate(utils.zlib.deflate(utils.buffer.from('洛雪 zlib roundtrip', 'utf8'))), 'utf8')"), "洛雪 zlib roundtrip")
  }
  func testZlibInflateExternalZlibData() {
    // node zlib.deflateSync(Buffer.from('hello')) 实测 base64 fixture
    XCTAssertEqual(evalUtils("var result = utils.buffer.bufToString(utils.zlib.inflate(utils.buffer.from('eJzLSM3JyQcABiwCFQ==', 'base64')), 'utf8')"), "hello")
  }
}
```
（fixture `eJzLSM3JyQcABysBRw==` 须先用 node `zlib.deflateSync(Buffer.from('hello')).toString('base64')` 核实替换。）

- [ ] **Step 2: 运行验证失败** Expected FAIL。
- [ ] **Step 3: 实现**：ZlibBridge（adler32 查表或循环；inflate 容错 raw deflate 无头数据？仅标准 zlib+raw 两态裁定：头两字节 CMF&0x0f==8 且 (CMF<<8|FLG)%31==0 → zlib 否则按 raw）；SourceRuntime 注入两桥（base64→Data→处理→base64）；preload 取消注释并接 nativeFuncs.utils_zlib_inflate/deflate（buffer→b64→桥→b64→buffer），buffer.from/bufToString/randomBytes 按 Android preload :385-425/:352-384 逐字移植（binary 抛错语义保留）。
- [ ] **Step 4: 运行验证通过** Expected PASS（6 用例）+ 全量（现 337）。
- [ ] **Step 5: Commit** `feat: user-api runtime buffer, randomBytes and zlib bridge`

---

### Task 2: pic action provider（TDD）

**Files:**
- Modify: `LxMusic/Core/SourceEngine/ScriptSourceManager.swift`（picURL(for:) async throws -> URL?，走激活脚本 action pic，校验 string ≤2048 /^https?:/，20s 超时同 musicUrl）
- Modify: 封面消费点（NowPlayingView 封面页 AsyncImage：user-api 激活时先 picURL 失败回退 song.picUrl；OnlineSongRow 无封面不动）
- Test: `LxMusicTests/ScriptSourcePicTests.swift`（Fake runtime 注入：合法 url 返回/非 https 拒绝/超 2048 拒绝/脚本无 pic action→nil 回退）

- [ ] **Step 1: 失败测试** 4 用例照上述。
- [ ] **Step 2: 验证 FAIL。**
- [ ] **Step 3: 实现**（对照 preload:217-260 校验与 index.ts:87-170 action 分发；supportActions 非 local 源仅 musicUrl→pic 返回 nil）。
- [ ] **Step 4: 验证 PASS + 全量。**
- [ ] **Step 5: Commit** `feat: user-api pic action with url validation and cover fallback`

---

### Task 3: 设置页壳 + Basic + Player 分组

**Files:**
- Modify: `LxMusic/Features/Settings/SettingsView.swift`（重建：横向 Tab 导航 10 组高50 选中 c-primary 背景+单页 ScrollView 锚点滚动 scrollTo 组 id）
- Create: `LxMusic/Features/Settings/SettingsComponents.swift`（LxSection 左5px竖线标题/LxCheckRow 开关行 paddingLeft25/LxRadioGroup 内联单选 need 语义已选 disabled/LxInputRow onBlur 回写/LxSliderRow）
- Create: `LxMusic/Features/Settings/BasicSettingsGroup.swift`、`PlayerSettingsGroup.swift`、`ThemeGridPicker.swift`

- [ ] **Step 1: 壳+通用件**：10 组 id/标题 i18n（setting_basic/setting_player/... 核对 lang 键）；Tab 点击 scrollTo 锚点；滚动时当前组高亮可选（最简：点击高亮）。
- [ ] **Step 2: Basic**：9 开关（键见参考）+ThemeGridPicker（16 主题色块 29 圆角4 外框36 选中描边 c-theme；默认仅选中+显示更多展开全网格；点击 themeManager.apply 即时）+drawerLayoutPosition 单选+langId 单选（zh-cn/zh-tw/en-us 即时 i18n.apply）+FontSize 六档单选+预览文字（字号乘数应用全局？Android fontSize 乘数全局 UI——iOS 裁定：存键+预览，全局应用记 Backlog）+shareType+apiSource 单选（内置「默认音源」+用户脚本名，写 common.apiSource，T5 接激活逻辑前先写键）+sourceNameType。
- [ ] **Step 3: Player**：10 开关+cacheSize 输入（numberPad onBlur parseInt NaN/负→空 上限1GB 回写）+playQuality 四档内联单选（写键即时，ScriptSourceManager 读键已 S5 接）。
- [ ] **Step 4: 构建+全量测试** 无回归。
- [ ] **Step 5: Commit** `feat: settings shell with basic and player groups`

---

### Task 4: 其余八分组

**Files:**
- Create: `LxMusic/Features/Settings/OtherSettingsGroups.swift`（List/Search/LyricDesktop/Backup/Other/Version 组）
- Modify: `SettingsView.swift` 装配、`SyncSettingsSection.swift` 核对（host 校验/历史）、`AboutView.swift` 核对链接齐

- [ ] **Step 1: List/Search**：List 三开关+addMusicLocationType 单选；Search 两开关（键名以 defaultSetting.ts 为准核对 LxSettings）。
- [ ] **Step 2: LyricDesktop**：整组控件置灰+组内说明「iOS 暂不支持桌面歌词」（Backlog），键仍显示当前值。
- [ ] **Step 3: Backup**：列表导入（DocumentPickerPresenter .lxmc→LxmcImporter，冲突覆盖/复制确认复用 ListManageMenu 逻辑抽公共？最简复用 importer API+alert）/导出全部（encodeAll→分享）。
- [ ] **Step 4: Other**：资源缓存（URLCache.diskCapacity+音乐 URL 缓存目录大小 sizeFormate 显示+confirm 清除）、MetaCache（OnlineSourceCache 计数+清除，读现有缓存 API）、DislikeList 置灰(S7)、Log（显示日志条数+清除，若 iOS 无日志系统则置灰 Backlog）。
- [ ] **Step 5: Version/About**：当前版本（Bundle info CFBundleShortVersionString）+检查更新按钮→alert「已是最新版本」（更新通道 Backlog）；About 四链接+许可协议入口（Pact 弹窗 S7，先链接）。
- [ ] **Step 6: 构建+全量测试。**
- [ ] **Step 7: Commit** `feat: settings remaining eight groups`

---

### Task 5: user-api 管理 Android 语义

**Files:**
- Modify: `LxMusic/Core/SourceEngine/ScriptStore.swift`（importOnline(url:) async throws（https 校验+9MB 上限）、delete(id:)（当前激活→回退 default）、上限20、元数据截断 name24/desc36/author56/homepage1024/version36 核对现有解析）
- Modify: `LxMusic/Core/SourceEngine/ScriptSourceManager.swift`（激活脚本=common.apiSource（"default"→内置 default-source.js；user_api id→该脚本），替换 enabledScripts 顺序回退；加载失败 errorMessage 不静默回退多脚本）
- Modify: `LxMusic/Features/Settings/SourceManagerView.swift`（行：name+v版本+author+desc+updateAlert 开关+×删除 confirm；选中=apiSource 高亮单选；导入两入口 local/online URL 输入 alert；上限20 toast）
- Test: `LxMusicTests/ScriptStoreTests.swift`（追加：online 校验/9MB/上限20/删除回退/元数据截断）+ ScriptSourceManager 激活单选测试

- [ ] **Step 1: 失败测试**（Store 层 6 用例+manager 激活 2 用例）。
- [ ] **Step 2: 验证 FAIL。**
- [ ] **Step 3: 实现**（迁移：旧 enabledScripts 多启用→取首个 enabled 映射为 apiSource 一次迁移）。
- [ ] **Step 4: 验证 PASS + 全量。**
- [ ] **Step 5: Commit** `feat: user-api single-active source, online import and management semantics`

---

### Task 6: 收尾（截图/测试/IPA/backlog）

- [ ] **Step 1: 构建+全量测试+模拟器截图**：设置 10 组 Tab 导航/Basic 主题网格展开+切换即时生效/字号预览/Player 音质单选/缓存输入校验/Backup 导出分享/Other 缓存清除 confirm/音源管理在线导入+单选+删除回退/脚本 utils zlib 生效（导入含 zlib 调用的测试脚本验证 musicUrl 或 eval）。截图 /tmp/s6-*.png 逐张 Read，缺陷即修。
- [ ] **Step 2: unsigned IPA**（Release generic/platform=iOS CODE_SIGNING_ALLOWED=NO→Payload zip，报体积 sha256）。
- [ ] **Step 3: Backlog 追加 Sprint 6 段**：桌面歌词整组、fontSize 全局应用、Pact 弹窗(S7)、检查更新通道、DislikeList(S7)、Log 系统、横屏设置布局、useSystemFileSelector/alwaysKeepStatusbarHeight iOS 语义置灰裁定。
- [ ] **Step 4: Commit** `feat: settings full replication wrap-up, sprint 6`

## Sprint 6 验收
- 设置 10 分组全量键控件对齐 Android（内联单选/开关即时/输入校验）；主题网格即时切换；user-api 单选激活+在线导入+删除回退+上限20；utils.buffer/zlib/randomBytes 与 pic action 可用（单测锁定）；全量测试绿；IPA。
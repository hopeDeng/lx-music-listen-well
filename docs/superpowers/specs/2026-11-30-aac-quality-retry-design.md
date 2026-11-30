# iOS 音源 AAC URL 逐级重试设计

**日期：** 2026-11-30

**目标：**
- 修复 iOS 上 Pro 脚本在部分酷我歌曲的 `128k` 档返回 `.aac` URL 后，AVPlayer 播放失败并回退到其它源的问题。
- 保持「同一个激活脚本优先」的现有策略：仅在脚本返回的 URL 不可用时，尝试同一脚本的更高档位。
- 不修改播放器层、不修改 JS 运行时层、不处理「無名」语音提示源。

## 背景与证据

- 用户导出的 `/Users/hope_deng/Downloads/LxMusic-debug-trace 2.ips` 中有 917 条日志，抽取为 `/tmp/lx-exported-debug-trace.log`。
- `142801/kw` 与 `56123582/kw` 在 Pro 的 `128k` 档返回 `.aac` URL，紧接出现：
  - `player item failed ... com.apple.coreaudio.avfaudio错误1937337955`
  - `1937337955` 即 `0x73796e63`，字符为 `sync`。
- 下载的 AAC 样本 `http://car-bj.kuwo.cn/f42b5c7aaf7b435035428ae40ff12af3/6b0d24df/lu/resource/a1/32/15/3943077355.aac` 实际是 `ISO Media, MP4 v2 [ISO 14496-14]`，`ffprobe` 识别为 AAC/44.1kHz/双声道/286 秒；桌面端可解析，但 iOS AVPlayer 报上述错误。
- 对同一 `nmobi.kuwo.cn/mobi.s` 接口保持 `rid=56123582`、`source=kwplayercar_ar_6.0.0.9_B_jiakong_vh.apk`、`user/loginUid` 不变：
  - `br=128kmp3` 返回 `.aac`
  - `br=320kmp3`、`2000kflac`、`4000kflac` 均返回可播 `.mp3`
- `22846462/kw` 在 `128k` 档返回 `.mp3`，未见紧随的 AVPlayer 失败。

## 已确认决策

- 修复范围：只做 AAC 重试；不做「無名」11 秒语音提示 URL 拦截。
- 重试策略：逐级向上重试，不跳档；请求报错也继续下一档，最后失败再走现有 fallback。
- 适用范围：所有脚本通用，不按脚本名或 `source` 硬编码。
- 实现位置：`ScriptSourceManager.musicURL(for:sourceID:)`。
- 完成标准：TDD 单测 + 全量测试 + `git diff --check` + 新 IPA；用户在真机复测两首歌。
- 不执行 `git add` / `git commit`。

## 方案选择

### 采用：ScriptSourceManager 内逐级重试

- `ScriptSourceManager` 已经负责质量解析、loaded source 选择、调用脚本和日志，重试逻辑放在这里最集中。
- 不改变 `PlaybackController` 的候选源/fallback 状态机。
- 不改变 `SourceRuntime` 的 JS 调用协议。
- 单元测试可直接用现有 `ScriptSourceManagerTests` 的 JS 脚本回显质量。

### 不采用：PlaybackController 播放失败后重试

- 更贴近真实失败点，但要把 URL 失败回传到源候选状态机，改动面更大。
- 会让播放层承担音源质量选择职责，边界不清。

### 不采用：SourceRuntime 内部重试

- `SourceRuntime` 不知道歌曲元数据、脚本声明的质量链和上层 fallback 规则。
- 容易在 runtime 与 manager 之间形成重复质量逻辑。

## 架构与组件设计

### ScriptSourceManager

- 将 `musicURL(for:song:sourceID:)` 中「解析质量 + 调一次 runtime」拆成两步：
  - 公共入口继续解析 `QualityResolver.resolve(...)` 得到当前档。
  - 新增私有 helper，用指定 `quality` 调用同一个已加载脚本的 `runtime.musicURL(...)`，返回 URL 或抛出错误。
- 公共入口得到首个 URL 后:
  - `url.pathExtension.lowercased() == "aac"`：进入重试。
  - 其它扩展名或空扩展名：直接返回。
- 重试候选：
  - 只取当前 `loaded.info.sources[song.source]?.qualitys` 中声明的档位。
  - 按固定顺序 `128k → 320k → flac → flac24bit` 排序。
  - 只选严格高于首次解析档位的候选。
  - 不按歌曲元数据 `_qualitys` / `_types` 过滤；实测 `56123582` 的歌曲元数据只有 `128k`，但脚本用 `320k` 参数能返回可播 MP3。
- 重试循环：
  - 每个候选调用同一 helper。
  - URL 非 `.aac`：立即返回该 URL。
  - URL 仍是 `.aac`：继续下一档。
  - 请求抛错：记录错误并继续下一档。
  - 所有候选耗尽：抛出 `SourceRuntimeError.qualityUnavailable`。
- 不修改 `quality(for:)` 现有的用户档位展示逻辑；用户设置仍保持原值。

### PlaybackController

- 不修改。
- 收到 manager 抛出的错误时，继续按现有候选源/fallback 逻辑处理。
- `currentPlayedSourceName` 仍是实际成功播放的候选源名称。

### SourceRuntime / PlayerEngine

- 不修改。
- 不改变 `lx.request` 调用方式、JS 事件协议或 AVPlayer 配置。

## 数据流与错误处理

- 正常路径：`song → 当前质量 → 脚本 URL → 非 .aac → 播放`。
- AAC 路径：`song → 当前质量 → 脚本返回 .aac → 更高档逐个请求 → 第一个非 .aac URL → 播放`。
- 全部 AAC 或全部失败：抛出 `qualityUnavailable`，现有 fallback 接管。
- 只判断 URL path 的扩展名，带 query 的 URL 也按 path 判断。
- `.m4a` 不在本次重试范围；它可能是合法且可播放的 AAC 容器。
- 重试发生在取得 URL 阶段，早于 AVPlayer 起播；不会留下失败 item，也不需要清理播放状态。
- 同一首歌每次重试质量上限由脚本声明决定，避免无限循环。

## 文件范围

- 修改：`LxMusic/Core/SourceEngine/ScriptSourceManager.swift`
- 修改：`LxMusicTests/ScriptSourceManagerTests.swift`
- 不修改：`LxMusic/Core/Playback/PlaybackController.swift`
- 不修改：`LxMusic/Core/Player/PlayerEngine.swift`
- 不修改：`LxMusic/Core/SourceEngine/SourceRuntime.swift`
- 不修改：`LxMusic/Features/Settings/SettingsView.swift`
- 不修改：`LxMusic/DesignSystem/ShareSheet.swift`
- 不修改：`LxMusic/Resources/music-sdk.js`、`Vendor/music-sdk/**`、`Tools/music-sdk/**`
- 不修改：`source/lx-玉宁熙.js`、`source/無名.js`

## 临时调试改动

- 当前工作树含本轮为取日志加入的临时导出/日志代码，包括 `SettingsView.swift` 的「分享调试日志（临时）」按钮、`DebugTrace` 导出接口及多文件日志。
- 正式实现前先还原这些临时改动，使修复基于干净的生产代码。
- 若要保留最小必要日志，只能在确认不污染 UI 和导出行为时保留；默认不保留。

## 测试策略

- 采用 TDD：先写失败测试，确认 RED，再实现，最后 GREEN。
- 在 `ScriptSourceManagerTests.swift` 增加脚本回显质量并在 `128k` 返回 `.aac`：
  - `testMusicURLRetriesHigherQualityWhenAACReturned`：断言最终返回 `https://cdn.example.com/320k.mp3`。
  - `testMusicURLContinuesAfterHigherQualityRequestFails`：`320k` 抛错、`flac` 返回 `.mp3`，断言最终返回 `flac.mp3`。
  - `testMusicURLThrowsQualityUnavailableWhenAllHigherQualitiesReturnAAC`：断言抛出 `SourceRuntimeError.qualityUnavailable`。
- 断言重试不会修改用户设置中的 `player.playQuality`。
- 全量测试应通过，0 failures；`git diff --check` 通过。

## 验证与交付

- 打包新的临时真机 IPA 供用户复测；包内不保留「分享调试日志（临时）」按钮。
- 用户在真机复测：
  - `22846462/kw` 「讲不出再见」
  - `56123582/kw` 「大哥你好吗」
- 成功标准：两首歌都由 Pro 脚本的可播 URL 起播，不再因 `.aac` 错误回退到「無名」或播放 11 秒语音提示。
- 不创建 commit；交付路径和 SHA256 在最终回复中给出。

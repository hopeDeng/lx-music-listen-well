# LxMusic (iOS)

原生 iOS 版音乐播放器。已完成：示例歌单 → JavaScriptCore 音源脚本 → AVPlayer 播放 → 后台/锁屏控制；五平台在线搜索、联想/热搜/历史、歌单搜索与分类、五平台排行榜。

## 环境

- Xcode 16+
- XcodeGen（`brew install xcodegen` 或使用现有安装）
- iOS 15.0+

## 生成与运行

```bash
xcodegen generate
open LxMusic.xcodeproj
```

命令行构建：

```bash
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,name=iPhone 16' build
```

测试：

```bash
xcodebuild test -project LxMusic.xcodeproj -scheme LxMusic \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

## 音源脚本

- 首次启动会安装 `LxMusic/Resources/default-source.js`。
- 设置页可从「文件」导入其他 `.js` 音源脚本。
- 脚本在 JavaScriptCore 中运行，宿主提供 HTTP、定时器、Base64、MD5、AES、RSA。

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
- `sync.sh` 会在同步后修补 wy `weapi` 的 `secretKey` 长度（上游随机数可能不足 16 位）。
- 应用通过 `NSAllowsArbitraryLoads` 允许各平台 HTTP 接口，仅用于个人自用。
- 若启动后搜索提示「缺少 music-sdk.js 资源」，先执行上面的构建命令。

## 界面

- 浏览层使用底部四个 Tab（音乐库/搜索/排行榜/设置），MiniPlayer 固定在 TabBar 上方。
- 搜索页：胶囊搜索框、平台 chips、历史/热搜空态、联想、单曲/歌单分段、歌单双列网格。
- 歌单与榜单详情：红色渐变头图 + 播放全部 + 统一歌曲行。
- 点击 MiniPlayer 打开沉浸式播放页：黑胶封面/歌词切换、进度拖动、循环模式、播放队列。
- 歌词优先取自定义音源，失败回退内置 musicSdk；设计系统位于 `LxMusic/DesignSystem/`。
- 开发节奏见 `docs/superpowers/plans/2026-11-16-agile-backlog.md`。

## 已知限制

- 播放 URL 依赖用户导入的自定义音源脚本；musicSdk 内置 `api-source` 为空，无法直接取播放地址。
- wy 的歌曲搜索/歌单、kw 的榜单详情受上游 eapi `AES/ECB/NoPadding` 对齐限制，与 Android 版表现一致。

## 未完成

歌单持久化、下载、同步、主题、本地音乐导入、更多菜单（下一首播放/收藏）、最近播放分组。

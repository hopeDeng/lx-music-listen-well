# 动听音悦 (iOS)

基于洛雪音乐生态的原生 iOS 版音乐播放器。已完成：示例歌单 → JavaScriptCore 音源脚本 → AVPlayer 播放 → 后台/锁屏控制；五平台在线搜索、联想/热搜/历史、歌单搜索与分类、五平台排行榜。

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

打包 TrollStore 安装包（未签名 arm64 IPA）：

```bash
xcodebuild -project LxMusic.xcodeproj -scheme LxMusic -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/release \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
mkdir -p build/ipa/Payload
cp -R build/release/Build/Products/Release-iphoneos/LxMusic.app build/ipa/Payload/
cd build/ipa && zip -qry ../../DongTingYinYue-unsigned.ipa Payload
```

产物为 `DongTingYinYue-unsigned.ipa`，可直接导入 TrollStore 安装（显示名为「动听音悦」）。

## 音源脚本

- 首次启动会安装 `LxMusic/Resources/default-source.js`。
- 设置页可从「文件」导入多个 `.js` 音源脚本（也可在这里管理音源）。
- 音源可勾选启用、拖动排序；播放地址与歌词按勾选顺序尝试，首选失败时依次回退到后面的音源。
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

- 渐变主题（动听音悦风格），无底部 Tab：首页搜索框直达搜索，头像进入我的；MiniPlayer 常驻底部，子页面均支持返回。
- 外观支持跟随系统/亮色/暗色三种模式，设置页即时切换并持久化，播放页同样跟随主题。
- 发现页：快捷入口（每日推荐/私人漫游/排行榜/歌单广场）、为你精选横向歌单、排行榜实时预览、猜你喜欢双列网格。
- 搜索页：胶囊搜索框、平台 chips、历史/热搜、联想、单曲/歌单分段、歌单广场分类。
- 歌单与榜单详情：封面/标题/简介三行头部，收藏歌单与「播放全部 N 首」并列；歌曲行封面左上角显示序号。
- 点击单曲即加入当前队列并立即播放，不替换已有播放列表；点击 MiniPlayer 打开全屏播放页。
- 歌曲长按「歌曲详情」：封面、来源/专辑/时长、歌词预览，以及播放/收藏/下一首/下载/加入歌单/评论/分享。
- 播放页右上角可打开歌词详情：点击歌词跳转、字号缩放、±0.5s 偏移（持久化）与重置、一键复制。
- 「我的」页：收藏、自建歌单、收藏歌单、最近播放，本地 JSON 持久化；底部提供设置与关于入口。
- 本地音乐：从系统「文件」导入 mp3/flac/m4a 等音频，直接以文件 URL 播放，不依赖音源脚本。
- 在线歌曲可长按「下载到本地」，进度与结果以顶部提示反馈；歌曲与播放页支持系统分享。
- 设置中可选音质（自动/128k/320k/FLAC/Hi-Res），不可用时自动回退；播放队列支持长按移除。
- 设置「音源」可导入多个脚本，勾选启用并拖动排序；按顺序回退，首个可用的音源负责播放地址与歌词。
- 设置「数据同步」可连接 lx-sync 同步服务（地址 + 连接码）：列表与不喜欢规则双向同步，支持合并/覆盖模式选择。
- 歌词优先取自定义音源，失败回退内置 musicSdk，仍失败时跨源按歌名+歌手匹配歌词；设计系统位于 `LxMusic/DesignSystem/`。

## 已知限制

- 播放 URL 依赖用户导入的自定义音源脚本；musicSdk 内置 `api-source` 为空，无法直接取播放地址。
- wy 的歌曲搜索/歌单、kw 的榜单详情受上游 eapi `AES/ECB/NoPadding` 对齐限制，与 Android 版表现一致。
- 播放页与歌曲详情可查看真实评论：热门/最新切换、分页加载、回复预览与点赞数。
- 数据同步依赖局域网内运行 lx-sync 服务端；首次连接需输入连接码，之后凭本机密钥自动认证。

## 未完成

暂无。

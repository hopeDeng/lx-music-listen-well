# LxMusic (iOS)

原生 iOS 版音乐播放器，当前完成纵向切片：示例歌单 → JavaScriptCore 音源脚本 → AVPlayer 播放 → 后台/锁屏控制。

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

## 未完成

搜索、歌单持久化、歌词、下载、同步、主题、本地音乐。

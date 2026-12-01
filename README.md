# LX Music Me (Rust + SwiftUI)

基于 **Rust + UniFFI + SwiftUI** 重新设计的现代轻量级跨端音乐播放器（支持 macOS & iOS），参考 `lx-music-desktop` 核心协议并去除 Electron 与历史兼容性包袱。

## 架构特点

- **Rust 核心 (`crates/lx-core`)**
  - **五大在线音乐平台 SDK**：网易云 (`wy`)、QQ音乐 (`tx`)、酷我 (`kw`)、酷狗 (`kg`)、咪咕 (`mg`)，已移除停服的历史源 (`xm`、`bd`)。
  - **100% 兼容 LX Music v2 自定义音源脚本**：内置 QuickJS (`rquickjs`) 引擎，完整实现 `globalThis.lx` (`request` / `on` / `send` / `utils.crypto` / `utils.buffer` / `utils.zlib`)，支持本地 `.js` 导入与在线 URL 导入。
  - **智能跨源自动换源**：首选音源无版权或解析失败时，按歌名/歌手/专辑/时长评分自动匹配其他平台。
  - **现代歌词解析引擎**：支持标准 LRC、逐字歌词（YRC / LX 格式）、双语翻译与罗马音时间轴对齐。
  - **并发下载 + 音频标签写入**：支持 `lofty` 自动写入 ID3/FLAC 标题、歌手、专辑、封面与内嵌歌词。
  - **本地 SQLite 持久化**：歌单、收藏、本地音乐扫描、歌词/URL 缓存、下载记录、不喜欢黑名单、搜索/播放历史、配置与 JSON 备份。
  - **多端同步**：内置 WebSocket 歌单同步客户端。
- **UniFFI 桥接层 (`crates/lx-ffi`)**：自动生成原生 Swift 异步绑定。
- **SwiftUI 跨端界面 (`apple/`)**：
  - macOS (`NavigationSplitView` + 桌面悬浮歌词窗口 + 快捷键菜单 + 媒体键) & iOS (`TabView` + `AVAudioSession` 后台播放 + 锁屏控制 `MPNowPlayingInfoCenter`) 共享一套 UI 代码。

## 构建与运行

### 打包 macOS 独立 `.app`
```bash
chmod +x scripts/build-macos.sh
./scripts/build-macos.sh
open "dist/LX Music Me.app"
```

### 编译 iOS XCFramework
```bash
chmod +x scripts/build-ios-xcframework.sh
./scripts/build-ios-xcframework.sh
```
然后在 Xcode 中打开 `apple/Package.swift` 即可选择 iOS 模拟器或真机运行。

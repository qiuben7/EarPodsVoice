# EarPodsVoice 施工日志

## 2027-01-01 — v1.0.0 独立开源版上线与核心排障

### 1. 架构与路线拍板
- 决定停用旧的 InShell `earpods-voice` 插件，避免双份维护，全面切到独立开源 macOS 菜单栏应用 **EarPodsVoice**（MIT 协议，纯 Swift 零依赖，仓库：`qiuben7/EarPodsVoice`）。
- 支持 3 种通用语音触发协议（按住说话 / 点按开关 / 双击触发）和常见预设（Gemini、Wispr Flow / Typeless、Superwhisper、MacWhisper、macOS 系统听写），并内置中英文界面自动跟随系统语言切换。

### 2. 视觉与图标定稿
- 确定黑白手绘极简风格的应用图标（复古小电脑 `>_` 声波 + 3.5mm 有线耳机线控），生成 `Resources/AppIcon.png`、`Resources/AppIcon.icns` 以及菜单栏专用单色 Retina 图标 `Resources/MenuBarIcon@2x.png`（`58×40` px）。
- 重写中英文 `README.md` / `README.zh-CN.md`：去掉生硬工程术语与假卡片排版，配两张同款手绘插画（头图 + 三键漫画），并处理成透明底深浅色自适应 PNG（`readme-hero-{light,dark}.png`、`readme-controls-{light,dark}.png`），通过 GitHub 原生 `<picture>` 标签自动融入深色/浅色模式。

### 3. 关键 Bug 修复与底层排障
- **访达显示禁止符号（🚫）**：`swiftc` 在 macOS 27.0.1 上默认编译出 `minos 28.0`。在 `scripts/build_app.sh` 中固定 `-target "$(uname -m)-apple-macos13.0"`，并在 ad-hoc 签名前清理扩展属性 `xattr -cr`。
- **退出或键盘打断后 Fn 键卡死**：在 `MenuBarApp.swift` 补齐 `SIGTERM` / `SIGINT` 信号捕获；在 `HeadsetController.shutdown()` 与外部 `Esc` / `Return` 状态同步时强制释放合成按住的修饰键并关闭 `IOHIDManager`。
- **已授辅助功能权限仍提示未授权**：`CGPreflightPostEventAccess()` 会在进程生命周期内缓存 `false`。改为 `AXIsProcessTrusted() || CGPreflightPostEventAccess()`，并在授权生效后自动重扫 HID 设备。
- **补齐实时运行日志**：新增 `AppLog` 实时写入 `/tmp/EarPodsVoice.log`（记录启动权限、HID 匹配、独占接管返回码、原始按键与拦截命中），并将接管失败原因透出到菜单栏状态行。
- **中键误播后台视频 & 音量键冲突（核心根因与双层拦截）**：
  - 通过 `ioreg -r -l -n AppleCS42L84Mikey` 查实：虽然 `IOHIDDeviceOpen(..., kIOHIDOptionsTypeSeizeDevice)` 返回 `0x0`，但 macOS 27 对内置 3.5mm 驱动限制了非特权应用的硬件独占（内核状态 `ClientSeized = No`），`WindowServer` 与 `mediaremoted` 仍会收到按键。
  - **第一层（`CGEventTap`）**：监听 `.cghidEventTap` 的 `NX_SYSDEFINED`（subtype 8），吞掉被接管的 `Play/Pause`（16）、`Volume +`（0）、`Volume -`（1），并为软件主动透传的媒体键打上 `syntheticEventTag` 放行标记。
  - **第二层（`MediaPlayer` / `MediaRemoteSink`）**：针对绕过 `CGEventTap` 的 `mediaremoted` 后台视频通道，注册 `MPRemoteCommandCenter` 并通过 `MPNowPlayingInfoCenter` 在接管期间及中键按下瞬间抢占「正在播放」焦点，彻底阻断后台视频误播；暂停接管或拔出耳机时自动释放。
  - 日志实测确认双层同时命中：`MEDIA_TAP swallow keyCode=16` + `MPRCC swallow togglePlayPause`。

### 4. 打包与 GitHub Releases 发版
- 本地安装固定版 `EarPodsVoice.app` 至 `/Applications`。
- 推送 `main` 与 `v1.0.0` 至 GitHub；排查并修复 GitHub Actions 报错 `The configuration 'macos-14-arm64-us-default' is not supported`，将 `.github/workflows/release.yml` 的 `runs-on` 升级为 `macos-latest`，成功自动构建并发布 `v1.0.0` 的 `EarPodsVoice-macOS.zip`。

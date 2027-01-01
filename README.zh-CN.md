<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="EarPodsVoice Icon" />
</p>

# EarPodsVoice

[English](README.md)

把 3.5mm 有线耳机（如 EarPods）的线控变成 **macOS 免提语音输入遥控器**，原生适配 **Gemini**、**Superwhisper**、**Wispr Flow**、**Typeless**、**MacWhisper**、**macOS 系统听写** 以及任意快捷键触发的语音输入工具。

- **零依赖**：纯 Swift（`AppKit` + `IOKit` + `CoreGraphics`），无 Electron、无 Python、不联网。
- **极轻常驻**：二进制约 200 KB、内存约 7 MB，仅驻留右上角菜单栏，不占 Dock。
- **安全独占**：只接管 3.5mm 有线耳机（`Product == "Headset" && Transport == "Audio"`），绝不影响键盘和鼠标。

---

## 为什么做这个工具（3.5mm 耳机的两个物理坑）

实测 3.5mm TRRS 有线耳机（含 EarPods）有两个绕不开的硬件特性：
1. **按住中键会把耳机麦克风线路物理短路到地（0 Ω）**——如果按传统方式「按住中键说话」，耳机麦会完全录不进声音。
2. **音量 `+` / `-` 键硬件上只发单击脉冲**——不支持长按。

**EarPodsVoice** 用一套顺手的免提交互彻底绕开了这两个限制：

| 耳机按键 | 默认动作 | 为什么顺手 |
| --- | --- | --- |
| **中键（`●`）** | **按一下松手**开始 / 结束免提录音 | 松手后延迟 60ms 触发，麦克风电路已恢复正常，收音清晰。 |
| **音量 `+`** | **第 1 下**：停录让文字上屏确认<br>**第 2 下**：发回车（`Return`）发送 | 避免识别还没看清就误发出去。 |
| **音量 `-`** | 录音中：发 `Esc` 取消录音<br>非录音：发 `⌘A + ⌫` 清空输入框 | 说错了不用碰键盘，一键重来。 |

三个按键都可以在菜单栏里随时改模式（包括恢复系统默认音量/播停，或改成 `+` 键一步直发）。

---

## 适配所有语音输入软件（3 种通用触发协议）

不需要给每个软件写专用代码，菜单栏直接内置 3 种触发协议 + 常用软件预设：

| 触发协议 | 内置预设 | 工作方式 |
| --- | --- | --- |
| **按住说话（Hold）** | **Gemini (macOS)**（`Fn`）、**Wispr Flow / Typeless**（`Fn`）、**Right Option Hold**（`右 ⌥`） | 中键松手后模拟持续按住目标键，按 `+` 或再按中键时松开。 |
| **点按开关（Toggle）** | **Superwhisper**（`⌥ Space`）、**Right Command Toggle**（`右 ⌘`） | 开始发一次点按，结束再发一次点按。 |
| **双击触发（Double-Tap）** | **macOS 系统听写**（双击 `Fn`） | 开始和结束时自动发快速双击。 |

也可以在菜单栏里自由组合触发协议与快捷键（`Fn`、`右 ⌥`、`右 ⌘`、`⌥ Space`、`⌃ Space`、`⌘⇧ Space`）。

---

## 安装与构建

### 方式一：源码一键编译（需安装 Xcode Command Line Tools）

```bash
git clone https://github.com/qiuben7/EarPodsVoice.git
cd EarPodsVoice
make app
```

编译好的应用在 `build/EarPodsVoice.app`（同时生成发布包 `dist/EarPodsVoice-macOS.zip`）。安装到「应用程序」：

```bash
make install
open /Applications/EarPodsVoice.app
```

### 方式二：直接下载 Release

1. 从 Releases 页面下载 `EarPodsVoice-macOS.zip` 并解压。
2. 把 `EarPodsVoice.app` 拖进 `/Applications`。
3. 开源构建未经过付费公证，首次打开前在终端执行一次解除隔离属性即可：
   ```bash
   xattr -cr /Applications/EarPodsVoice.app
   ```

---

## 所需 macOS 权限

首次打开时，菜单栏会提示你在 **系统设置 → 隐私与安全性** 中勾选两项权限：

1. **辅助功能（Accessibility）**：用于发送语音触发快捷键、回车和 `Esc`。
2. **输入监控（Input Monitoring）**：用于独占监听 3.5mm 耳机线控按键。

勾完后退出并重新打开 **EarPodsVoice** 即可生效。

---

## 配置文件路径

```text
~/Library/Application Support/EarPodsVoice/config.json
```

## 开源协议

[MIT](LICENSE)

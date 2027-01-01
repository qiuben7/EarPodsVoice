<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Resources/readme-hero-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="Resources/readme-hero-light.png" />
  <img alt="EarPodsVoice" src="Resources/readme-hero-light.png" width="340" />
</picture>

<h1>EarPodsVoice</h1>

<p>
  免费开源 · macOS 13+ · <a href="#装上它">下载 ›</a> · <a href="README.md">English</a>
</p>

</div>

## 三个键，刚好的节奏

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Resources/readme-controls-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="Resources/readme-controls-light.png" />
  <img alt="三个按键" src="Resources/readme-controls-light.png" width="680" />
</picture>

- **按一下 <kbd>●</kbd>** — 松手开始说话，再按一下停。不用一直死按着，手可以完全离开键盘。
- **按一下 <kbd>+</kbd>** — 第 1 下停录，先看一眼字对不对；第 2 下直接发送。
- **按一下 <kbd>−</kbd>** — 说话时按一下取消；平时按一下清空输入框重来。

开着它的时候，中键不会把后台视频吵醒，音量键也不会乱跳。想听歌了，点一下菜单栏「暂停」就恢复原样。

## 配谁都能用

Gemini、Wispr Flow、Typeless、Superwhisper、MacWhisper、Mac 自带听写，顶部菜单栏里点一下就能切换。每个键也能改回系统默认。

## 安安静静待在角落

没有主窗口。不占程序坞。不联网。不弹窗打扰。平时只是一只蹲在顶部菜单栏里的小图标。

## 装上它

1. 去右侧 **Releases** 下载 `EarPodsVoice-macOS.zip`，解压后拖进「应用程序」。
2. 第一次打开前，在「终端」里贴这一行回车放行（只用做这一次）：
   ```bash
   xattr -cr /Applications/EarPodsVoice.app
   ```
3. 打开软件，跟着提示把「辅助功能」和「输入监控」两个开关打开，重启一下就好了。

<details>
<summary>从源码构建</summary>

```bash
git clone https://github.com/qiuben7/EarPodsVoice.git
cd EarPodsVoice
make install && open /Applications/EarPodsVoice.app
```

</details>

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Resources/readme-hero-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="Resources/readme-hero-light.png" />
  <img alt="EarPodsVoice" src="Resources/readme-hero-light.png" width="340" />
</picture>

<h1>EarPodsVoice</h1>

<p>
  Free &amp; open source · macOS 13+ · <a href="#install">Download ›</a> · <a href="README.zh-CN.md">中文</a>
</p>

</div>

## Three buttons, simple rhythm

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Resources/readme-controls-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="Resources/readme-controls-light.png" />
  <img alt="Three buttons" src="Resources/readme-controls-light.png" width="680" />
</picture>

- **Tap <kbd>●</kbd>** — release and talk; tap again to stop. Hands-free, no holding down.
- **Tap <kbd>+</kbd>** — 1st tap stops so you can check the text; 2nd tap sends it.
- **Tap <kbd>−</kbd>** — cancels while talking, or clears the text box when idle.

While it's on, your buttons won't wake up background videos or jump your volume. Click **Pause** in the menu bar anytime to get normal music controls back.

## Works with your voice app

Gemini, Wispr Flow, Typeless, Superwhisper, MacWhisper, macOS Dictation—pick yours from the menu bar. Every button is customizable.

## Quiet by default

No main window. No Dock icon. No network. No pop-ups. Just a tiny icon sitting quietly in your menu bar.

## Install

1. Download `EarPodsVoice-macOS.zip` from **Releases**, unzip, and drag it into **Applications**.
2. Before first launch, run this once in **Terminal** so macOS lets it open:
   ```bash
   xattr -cr /Applications/EarPodsVoice.app
   ```
3. Open the app, turn on **Accessibility** and **Input Monitoring** when asked, and relaunch.

<details>
<summary>Build from source</summary>

```bash
git clone https://github.com/qiuben7/EarPodsVoice.git
cd EarPodsVoice
make install && open /Applications/EarPodsVoice.app
```

</details>

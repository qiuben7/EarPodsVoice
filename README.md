<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="EarPodsVoice Icon" />
</p>

# EarPodsVoice

[中文说明](README.zh-CN.md)

Turn your 3.5mm wired EarPods inline remote into a **hands-free macOS voice input controller** for **Gemini**, **Superwhisper**, **Wispr Flow**, **Typeless**, **MacWhisper**, **macOS Dictation**, and any shortcut-triggered voice tool.

- **Zero dependencies**: Pure Swift (`AppKit` + `IOKit` + `CoreGraphics`), no Electron, no Python, no network access.
- **Tiny footprint**: ~200 KB binary, ~7 MB RAM, menu bar only (no Dock icon).
- **Safe HID seize**: Exclusively intercepts only the 3.5mm wired headset (`Product == "Headset" && Transport == "Audio"`), never touching your keyboard or mouse.

---

## Why This Exists (The 3.5mm Hardware Quirks)

On 3.5mm TRRS wired headsets (such as EarPods):
1. **Holding the center button physically shorts the microphone line to ground (0 Ω)** — so traditional push-to-talk with the headset mic records pure silence.
2. **Volume `+` and `-` only emit single click pulses** — they cannot be held down.

**EarPodsVoice** solves both with a clean, hands-free workflow:

| Headset Button | Default Action | Why It Works |
| --- | --- | --- |
| **Center (`●`)** | Tap once to **start / stop** hands-free recording | Triggers 60ms *after release*, so the mic line is unshorted and captures crisp audio. |
| **Volume `+`** | **1st tap**: stop recording & review text<br>**2nd tap**: press `Return` to send | Prevents accidental sends before you verify the transcription. |
| **Volume `-`** | While recording: `Esc` to cancel<br>When idle: `⌘A + ⌫` to clear input | One-click redo without reaching for the keyboard. |

All three buttons are customizable from the menu bar (including restoring default media/volume behavior or one-step direct send).

---

## Supported Voice Apps (3 Universal Trigger Protocols)

Instead of hardcoding one app, EarPodsVoice abstracts macOS voice input into 3 protocols with built-in presets:

| Protocol | Built-in Presets | How EarPodsVoice Drives It |
| --- | --- | --- |
| **Hold-to-Talk** | **Gemini (macOS)** (`Fn`), **Wispr Flow / Typeless** (`Fn`), **Right Option Hold** (`Right ⌥`) | Simulates holding the key down after center tap release, then releases on `+` or center tap. |
| **Tap-to-Toggle** | **Superwhisper** (`⌥ Space`), **Right Command Toggle** (`Right ⌘`) | Sends one shortcut tap to start, and another tap to stop. |
| **Double-Tap** | **macOS Dictation** (`Fn × 2`) | Sends a clean double-tap to start and stop. |

You can also mix and match any trigger protocol with `Fn`, `Right ⌥`, `Right ⌘`, `⌥ Space`, `⌃ Space`, or `⌘⇧ Space` directly from the menu bar.

---

## Installation

### Option 1: Build from Source (Requires Xcode Command Line Tools)

```bash
git clone https://github.com/qiuben7/EarPodsVoice.git
cd EarPodsVoice
make app
```

The compiled app is at `build/EarPodsVoice.app` (and zipped at `dist/EarPodsVoice-macOS.zip`). To install into `/Applications`:

```bash
make install
open /Applications/EarPodsVoice.app
```

### Option 2: Download from Releases

1. Download `EarPodsVoice-macOS.zip` from the Releases page and unzip it.
2. Move `EarPodsVoice.app` to `/Applications`.
3. Because community builds are ad-hoc signed (not notarized), remove the quarantine attribute once before opening:
   ```bash
   xattr -cr /Applications/EarPodsVoice.app
   ```

---

## Required macOS Permissions

On first launch, EarPodsVoice will prompt you to grant two standard permissions in **System Settings → Privacy & Security**:

1. **Accessibility** — required to inject your voice trigger shortcut, `Return`, and `Esc`.
2. **Input Monitoring** — required to exclusively intercept the 3.5mm headset remote buttons.

After enabling both, quit and relaunch **EarPodsVoice**.

---

## Configuration

Settings are stored locally in:
```text
~/Library/Application Support/EarPodsVoice/config.json
```

## License

[MIT](LICENSE)

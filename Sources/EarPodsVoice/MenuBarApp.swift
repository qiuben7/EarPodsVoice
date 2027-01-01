import Foundation
import AppKit

final class LaunchAtLoginManager {
    private static let label = "com.earpodsvoice.app"
    private static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func toggle() {
        if isEnabled {
            try? FileManager.default.removeItem(at: plistURL)
        } else {
            let execPath = Bundle.main.executablePath ?? CommandLine.arguments[0]
            let dict: [String: Any] = [
                "Label": label,
                "ProgramArguments": [execPath],
                "RunAtLoad": true,
                "KeepAlive": false
            ]
            try? FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0) {
                try? data.write(to: plistURL, options: .atomic)
            }
        }
    }
}

final class MenuBarAppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = HeadsetController()
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private var sigTermSource: DispatchSourceSignal?
    private var sigIntSource: DispatchSourceSignal?
    private var permissionPollTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.delegate = self
        statusItem.menu = menu

        installSignalHandlers()

        controller.onStateChange = { [weak self] in
            self?.updateStatusIcon()
        }
        controller.start()
        updateStatusIcon()

        if !controller.permissionsReady {
            startPermissionPolling()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.showPermissionOnboarding()
            }
        }
    }

    private func startPermissionPolling() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            if self.controller.permissionsReady {
                timer.invalidate()
                self.permissionPollTimer = nil
                self.controller.applyEnabledState()
                self.updateStatusIcon()
            }
        }
    }

    private func installSignalHandlers() {
        signal(SIGTERM, SIG_IGN)
        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler { [weak self] in
            self?.controller.shutdown()
            NSApp.terminate(nil)
        }
        term.resume()
        sigTermSource = term

        signal(SIGINT, SIG_IGN)
        let intr = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        intr.setEventHandler { [weak self] in
            self?.controller.shutdown()
            NSApp.terminate(nil)
        }
        intr.resume()
        sigIntSource = intr
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }

    private lazy var customMenuBarIcon: NSImage? = {
        guard let url = Bundle.main.url(forResource: "MenuBarIcon@2x", withExtension: "png"),
              let img = NSImage(contentsOf: url) else {
            return nil
        }
        img.size = NSSize(width: 29, height: 20)
        img.isTemplate = true
        return img
    }()

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let tooltip: String
        if !controller.config.enabled {
            button.appearsDisabled = true
            tooltip = L10n.t("EarPodsVoice — 已暂停", "EarPodsVoice — Paused")
        } else if !controller.permissionsReady {
            button.appearsDisabled = false
            tooltip = L10n.t("EarPodsVoice — 需要开启辅助功能与输入监控权限", "EarPodsVoice — Permissions Required")
        } else if controller.voiceActive {
            button.appearsDisabled = false
            tooltip = L10n.t("EarPodsVoice — 免提录音中...", "EarPodsVoice — Recording...")
        } else {
            button.appearsDisabled = false
            tooltip = controller.headsetConnected
                ? L10n.t("EarPodsVoice — 已就绪", "EarPodsVoice — Ready")
                : L10n.t("EarPodsVoice — 未检测到 3.5mm 有线耳机", "EarPodsVoice — No 3.5mm Headset")
        }

        if controller.voiceActive, let micImg = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: "EarPodsVoice") {
            micImg.isTemplate = true
            button.image = micImg
        } else if let custom = customMenuBarIcon {
            button.image = custom
        } else if let fallback = NSImage(systemSymbolName: "headphones", accessibilityDescription: "EarPodsVoice") {
            fallback.isTemplate = true
            button.image = fallback
        } else {
            button.title = controller.voiceActive ? "REC" : "EPV"
        }
        button.toolTip = tooltip
    }

    private func showPermissionOnboarding() {
        let alert = NSAlert()
        alert.messageText = L10n.t("需要开启两项 macOS 权限", "Permissions Needed for EarPodsVoice")
        alert.informativeText = L10n.t(
            """
            EarPodsVoice 需要以下两项权限才能接管 3.5mm 耳机按键并触发语音输入：

            1. 辅助功能 — 用于发送语音快捷键、回车和 Esc
            2. 输入监控 — 用于独占监听 3.5mm 耳机线控按键

            在「系统设置」中开启 EarPodsVoice 后，重新打开即可生效。
            """,
            """
            EarPodsVoice needs two macOS permissions to intercept 3.5mm headset buttons and trigger your voice input shortcut:

            1. Accessibility — to send your voice shortcut & Return/Esc
            2. Input Monitoring — to listen to the 3.5mm headset buttons

            Enable EarPodsVoice in System Settings, then relaunch the app.
            """
        )
        alert.addButton(withTitle: L10n.t("打开辅助功能设置", "Open Accessibility Settings"))
        alert.addButton(withTitle: L10n.t("打开输入监控设置", "Open Input Monitoring"))
        alert.addButton(withTitle: L10n.t("稍后设置", "Later"))
        let resp = alert.runModal()
        if resp == .alertFirstButtonReturn {
            openAccessibilitySettings()
        } else if resp == .alertSecondButtonReturn {
            openInputMonitoringSettings()
        }
    }

    // MARK: - NSMenuDelegate
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let cfg = controller.config

        // Header Status
        let statusText: String
        if !cfg.enabled {
            statusText = L10n.t("状态：已暂停", "Status: Paused")
        } else if !controller.permissionsReady {
            statusText = L10n.t("状态：待授权（请开启下方权限）", "Status: Permissions Required")
        } else if controller.voiceActive {
            statusText = L10n.t("状态：免提录音中...", "Status: Recording...")
        } else if controller.headsetConnected && controller.headsetSeized {
            statusText = L10n.t("状态：已接管 3.5mm 有线耳机", "Status: Ready — 3.5mm Headset Seized")
        } else if controller.headsetConnected && !controller.headsetSeized {
            let reason = controller.lastSeizeError ?? L10n.t("未知原因", "Unknown")
            statusText = L10n.t("状态：未接管（\(reason)）", "Status: Seize failed (\(reason))")
        } else {
            statusText = L10n.t("状态：等待插入 3.5mm 有线耳机", "Status: Waiting for 3.5mm Headset")
        }
        let statusItemRow = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        statusItemRow.isEnabled = false
        menu.addItem(statusItemRow)

        let lastRow = NSMenuItem(
            title: L10n.t(
                "快捷键：\(cfg.triggerKey.displayName) · 最近：\(controller.lastEventSummary)",
                "Trigger: \(cfg.triggerKey.displayName) · Last: \(controller.lastEventSummary)"
            ),
            action: nil,
            keyEquivalent: ""
        )
        lastRow.isEnabled = false
        menu.addItem(lastRow)

        if !controller.permissionsReady {
            menu.addItem(.separator())
            let axState = controller.accessibilityGranted ? L10n.t("已开启", "OK") : L10n.t("未开启", "Missing")
            let axItem = NSMenuItem(
                title: L10n.t("开启「辅助功能」权限（\(axState)）...", "Grant Accessibility (\(axState))..."),
                action: #selector(openAccessibilitySettings),
                keyEquivalent: ""
            )
            axItem.target = self
            menu.addItem(axItem)

            let hidState = controller.hidGranted ? L10n.t("已开启", "OK") : L10n.t("未开启", "Missing")
            let hidItem = NSMenuItem(
                title: L10n.t("开启「输入监控」权限（\(hidState)）...", "Grant Input Monitoring (\(hidState))..."),
                action: #selector(openInputMonitoringSettings),
                keyEquivalent: ""
            )
            hidItem.target = self
            menu.addItem(hidItem)
        }

        menu.addItem(.separator())

        // Enable / Pause
        let toggleItem = NSMenuItem(
            title: cfg.enabled
                ? L10n.t("暂停接管耳机", "Pause Headset Control")
                : L10n.t("启用耳机接管", "Enable Headset Control"),
            action: #selector(toggleEnabled),
            keyEquivalent: "e"
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        // Voice App Presets
        let presetMenu = NSMenu()
        for preset in VoicePreset.all {
            let item = NSMenuItem(
                title: "\(preset.title)  [\(preset.subtitle)]",
                action: #selector(selectPreset(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = preset.id
            item.state = (cfg.presetId == preset.id) ? .on : .off
            presetMenu.addItem(item)
        }
        let presetRoot = NSMenuItem(title: L10n.t("语音软件预设", "Voice App Preset"), action: nil, keyEquivalent: "")
        presetRoot.submenu = presetMenu
        menu.addItem(presetRoot)

        // Trigger Protocol
        let protoMenu = NSMenu()
        for p in TriggerProtocol.allCases {
            let item = NSMenuItem(title: p.displayName, action: #selector(selectProtocol(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = p.rawValue
            item.state = (cfg.triggerProtocol == p) ? .on : .off
            protoMenu.addItem(item)
        }
        let protoRoot = NSMenuItem(title: L10n.t("触发方式", "Trigger Protocol"), action: nil, keyEquivalent: "")
        protoRoot.submenu = protoMenu
        menu.addItem(protoRoot)

        // Trigger Key
        let keyMenu = NSMenu()
        for k in TriggerKey.allCases {
            let item = NSMenuItem(title: k.displayName, action: #selector(selectTriggerKey(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = k.rawValue
            item.state = (cfg.triggerKey == k) ? .on : .off
            keyMenu.addItem(item)
        }
        let keyRoot = NSMenuItem(title: L10n.t("触发快捷键", "Trigger Shortcut"), action: nil, keyEquivalent: "")
        keyRoot.submenu = keyMenu
        menu.addItem(keyRoot)

        menu.addItem(.separator())

        // Button Mappings
        let centerMenu = NSMenu()
        for a in CenterAction.allCases {
            let item = NSMenuItem(title: a.displayName, action: #selector(selectCenter(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = a.rawValue
            item.state = (cfg.centerAction == a) ? .on : .off
            centerMenu.addItem(item)
        }
        let centerRoot = NSMenuItem(title: L10n.t("中键功能", "Center Button"), action: nil, keyEquivalent: "")
        centerRoot.submenu = centerMenu
        menu.addItem(centerRoot)

        let upMenu = NSMenu()
        for a in VolUpAction.allCases {
            let item = NSMenuItem(title: a.displayName, action: #selector(selectVolUp(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = a.rawValue
            item.state = (cfg.volUpAction == a) ? .on : .off
            upMenu.addItem(item)
        }
        let upRoot = NSMenuItem(title: L10n.t("音量 + 键功能", "Volume + Button"), action: nil, keyEquivalent: "")
        upRoot.submenu = upMenu
        menu.addItem(upRoot)

        let downMenu = NSMenu()
        for a in VolDownAction.allCases {
            let item = NSMenuItem(title: a.displayName, action: #selector(selectVolDown(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = a.rawValue
            item.state = (cfg.volDownAction == a) ? .on : .off
            downMenu.addItem(item)
        }
        let downRoot = NSMenuItem(title: L10n.t("音量 - 键功能", "Volume - Button"), action: nil, keyEquivalent: "")
        downRoot.submenu = downMenu
        menu.addItem(downRoot)

        menu.addItem(.separator())

        // Test & Utilities
        let testItem = NSMenuItem(title: L10n.t("测试语音触发（2 秒）", "Test Voice Trigger (2s)"), action: #selector(testTrigger), keyEquivalent: "t")
        testItem.target = self
        menu.addItem(testItem)

        let loginItem = NSMenuItem(title: L10n.t("开机自动启动", "Launch at Login"), action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = LaunchAtLoginManager.isEnabled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: L10n.t("退出 EarPodsVoice", "Quit EarPodsVoice"), action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions
    @objc private func toggleEnabled() {
        controller.config.enabled.toggle()
        controller.config.save()
        controller.applyEnabledState()
    }

    @objc private func selectPreset(_ sender: NSMenuItem) {
        guard let pid = sender.representedObject as? String,
              let preset = VoicePreset.all.first(where: { $0.id == pid }) else { return }
        controller.config.presetId = preset.id
        controller.config.triggerProtocol = preset.triggerProtocol
        controller.config.triggerKey = preset.triggerKey
        controller.config.save()
        updateStatusIcon()
    }

    @objc private func selectProtocol(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let p = TriggerProtocol(rawValue: raw) else { return }
        controller.config.presetId = "custom"
        controller.config.triggerProtocol = p
        controller.config.save()
    }

    @objc private func selectTriggerKey(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let k = TriggerKey(rawValue: raw) else { return }
        controller.config.presetId = "custom"
        controller.config.triggerKey = k
        controller.config.save()
    }

    @objc private func selectCenter(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let a = CenterAction(rawValue: raw) else { return }
        controller.config.centerAction = a
        controller.config.save()
    }

    @objc private func selectVolUp(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let a = VolUpAction(rawValue: raw) else { return }
        controller.config.volUpAction = a
        controller.config.save()
    }

    @objc private func selectVolDown(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let a = VolDownAction(rawValue: raw) else { return }
        controller.config.volDownAction = a
        controller.config.save()
    }

    @objc private func testTrigger() {
        controller.runTestTrigger()
    }

    @objc private func toggleLaunchAtLogin() {
        LaunchAtLoginManager.toggle()
    }

    @objc private func openAccessibilitySettings() {
        controller.requestAccessibilityPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openInputMonitoringSettings() {
        controller.requestInputMonitoringPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quitApp() {
        controller.shutdown()
        NSApp.terminate(nil)
    }
}

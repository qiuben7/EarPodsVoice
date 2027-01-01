import Foundation
import CoreGraphics

enum L10n {
    static var isChinese: Bool {
        Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") ?? false
    }

    static func t(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }
}

enum TriggerProtocol: String, Codable, CaseIterable {
    case hold = "hold"
    case toggle = "toggle"
    case doubleTap = "double_tap"

    var displayName: String {
        switch self {
        case .hold: return L10n.t("按住说话（Hold-to-Talk）", "Hold-to-Talk")
        case .toggle: return L10n.t("点按开关（Tap-to-Toggle）", "Tap-to-Toggle")
        case .doubleTap: return L10n.t("双击触发（Double-Tap）", "Double-Tap")
        }
    }
}

enum TriggerKey: String, Codable, CaseIterable {
    case fn = "fn"
    case rightOption = "right_option"
    case rightCommand = "right_command"
    case optionSpace = "option_space"
    case controlSpace = "control_space"
    case commandShiftSpace = "cmd_shift_space"

    var displayName: String {
        switch self {
        case .fn: return "Fn / Globe"
        case .rightOption: return L10n.t("右 Option（右 ⌥）", "Right Option (Right ⌥)")
        case .rightCommand: return L10n.t("右 Command（右 ⌘）", "Right Command (Right ⌘)")
        case .optionSpace: return "Option + Space (⌥ Space)"
        case .controlSpace: return "Control + Space (⌃ Space)"
        case .commandShiftSpace: return "Cmd + Shift + Space (⌘⇧ Space)"
        }
    }

    var isModifierOnly: Bool {
        switch self {
        case .fn, .rightOption, .rightCommand: return true
        case .optionSpace, .controlSpace, .commandShiftSpace: return false
        }
    }

    var virtualKey: CGKeyCode {
        switch self {
        case .fn: return 63
        case .rightOption: return 61
        case .rightCommand: return 54
        case .optionSpace, .controlSpace, .commandShiftSpace: return 49 // Space
        }
    }

    var modifierFlags: CGEventFlags {
        switch self {
        case .fn: return .maskSecondaryFn
        case .rightOption: return .maskAlternate
        case .rightCommand: return .maskCommand
        case .optionSpace: return .maskAlternate
        case .controlSpace: return .maskControl
        case .commandShiftSpace: return [.maskCommand, .maskShift]
        }
    }
}

struct VoicePreset {
    let id: String
    let title: String
    let subtitle: String
    let triggerProtocol: TriggerProtocol
    let triggerKey: TriggerKey

    static var all: [VoicePreset] {
        [
            VoicePreset(
                id: "gemini",
                title: "Gemini (macOS)",
                subtitle: L10n.t("按住 Fn", "Hold Fn"),
                triggerProtocol: .hold,
                triggerKey: .fn
            ),
            VoicePreset(
                id: "wispr",
                title: "Wispr Flow / Typeless",
                subtitle: L10n.t("按住 Fn", "Hold Fn"),
                triggerProtocol: .hold,
                triggerKey: .fn
            ),
            VoicePreset(
                id: "superwhisper",
                title: "Superwhisper",
                subtitle: L10n.t("开关 ⌥ Space", "Toggle ⌥ Space"),
                triggerProtocol: .toggle,
                triggerKey: .optionSpace
            ),
            VoicePreset(
                id: "macos_dictation",
                title: L10n.t("macOS 系统听写", "macOS Dictation"),
                subtitle: L10n.t("双击 Fn", "Double-Tap Fn"),
                triggerProtocol: .doubleTap,
                triggerKey: .fn
            ),
            VoicePreset(
                id: "right_opt_hold",
                title: L10n.t("右 Option 按住（MacWhisper / 自定义）", "Right Option Hold (MacWhisper / Custom)"),
                subtitle: L10n.t("按住右 ⌥", "Hold Right ⌥"),
                triggerProtocol: .hold,
                triggerKey: .rightOption
            ),
            VoicePreset(
                id: "right_cmd_toggle",
                title: L10n.t("右 Command 开关（自定义）", "Right Command Toggle (Custom)"),
                subtitle: L10n.t("开关右 ⌘", "Toggle Right ⌘"),
                triggerProtocol: .toggle,
                triggerKey: .rightCommand
            )
        ]
    }
}

enum CenterAction: String, Codable, CaseIterable {
    case tapToggle = "tap_toggle"
    case holdToggle = "hold_toggle"
    case holdVoice = "hold_voice"
    case passthrough = "passthrough"

    var displayName: String {
        switch self {
        case .tapToggle: return L10n.t("按一下免提开关（推荐）", "Tap to Start/Stop — Hands-Free (Recommended)")
        case .holdToggle: return L10n.t("长按松手开录", "Hold & Release to Start")
        case .holdVoice: return L10n.t("按住录音（仅限内置麦）", "Hold to Record — Built-in Mic")
        case .passthrough: return L10n.t("系统默认播放 / 暂停", "Play / Pause — System Default")
        }
    }
}

enum VolUpAction: String, Codable, CaseIterable {
    case send = "send"
    case sendDirect = "send_direct"
    case volume = "volume"

    var displayName: String {
        switch self {
        case .send: return L10n.t("第 1 下停录确认，第 2 下发送（推荐）", "1st Tap Stop & Review, 2nd Tap Send (Recommended)")
        case .sendDirect: return L10n.t("停录并直接发送", "Stop & Send Immediately")
        case .volume: return L10n.t("系统默认音量 +", "Volume Up — System Default")
        }
    }
}

enum VolDownAction: String, Codable, CaseIterable {
    case cancelClear = "cancel_clear"
    case esc = "esc"
    case volume = "volume"

    var displayName: String {
        switch self {
        case .cancelClear: return L10n.t("录音中取消 / 空闲时清空输入框（推荐）", "Cancel Recording / Clear Input (Recommended)")
        case .esc: return L10n.t("仅发 Esc", "Escape Only")
        case .volume: return L10n.t("系统默认音量 -", "Volume Down — System Default")
        }
    }
}

struct AppConfig: Codable {
    var schemaVersion: Int = 1
    var enabled: Bool = true
    var presetId: String = "gemini"
    var triggerProtocol: TriggerProtocol = .hold
    var triggerKey: TriggerKey = .fn
    var centerAction: CenterAction = .tapToggle
    var volUpAction: VolUpAction = .send
    var volDownAction: VolDownAction = .cancelClear
    var holdMs: Int = 250
    var sendDelayMs: Int = 650

    static var configURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport
            .appendingPathComponent("EarPodsVoice", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    static func load() -> AppConfig {
        guard let data = try? Data(contentsOf: configURL),
              let cfg = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            let fresh = AppConfig()
            fresh.save()
            return fresh
        }
        return cfg
    }

    func save() {
        let url = Self.configURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(self) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
